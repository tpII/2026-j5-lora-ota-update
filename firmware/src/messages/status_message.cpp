#include "status_message.h"

#include "../encoding/byte_order.h"
#include "link_quality.h"

namespace firmware {

// The byte vm carries the code of a VmFault in the bits of VM_STATUS_FAULT_MASK. The codes are
// wire format: they must run without gaps from None, code 0, and fit the mask.
static constexpr bool areVmFaultCodesContiguous() {
  for (size_t code = 0; code < VM_FAULT_COUNT; ++code) {
    if (!isKnownVmFault(static_cast<uint8_t>(code))) {
      return false;
    }
  }
  return !isKnownVmFault(static_cast<uint8_t>(VM_FAULT_COUNT));
}

static_assert(static_cast<uint8_t>(VmFault::None) == 0, "code 0 of the byte vm means no fault");
static_assert(areVmFaultCodesContiguous(), "the VmFault codes run from 0 to VM_FAULT_COUNT - 1");
static_assert(VM_FAULT_COUNT - 1 <= VM_STATUS_FAULT_MASK, "every VmFault code fits the byte vm");
static_assert((VM_STATUS_FAULT_MASK & VM_STATUS_FAILING_BIT) == 0,
              "the failing bit lies outside the fault code");

static uint8_t encodeVmStatus(VmFault lastFault, bool faultedSinceReport) {
  return static_cast<uint8_t>((static_cast<uint8_t>(lastFault) & VM_STATUS_FAULT_MASK) |
                              (faultedSinceReport ? VM_STATUS_FAILING_BIT : 0));
}

static VmFault decodeVmStatusFault(uint8_t status) {
  const uint8_t code = status & VM_STATUS_FAULT_MASK;
  return isKnownVmFault(code) ? static_cast<VmFault>(code) : VmFault::None;
}

// Writes the state that ends a reply. Returns its length.
static size_t encodeNodeState(const NodeState &state, uint8_t *output) {
  const uint8_t count =
      state.neighborCount <= MAXIMUM_NEIGHBORS ? state.neighborCount : MAXIMUM_NEIGHBORS;
  output[NODE_STATE_MODEL_OFFSET] = static_cast<uint8_t>(state.model);
  writeUint32(output + NODE_STATE_VERSION_OFFSET, state.version);
  writeUint32(output + NODE_STATE_AVAILABLE_OFFSET, state.available);
  output[NODE_STATE_VM_STATUS_OFFSET] = encodeVmStatus(state.lastFault, state.vmFailing);
  writeUint32(output + NODE_STATE_TRANSMITTED_OFFSET, state.transmitted);
  output[NODE_STATE_NEIGHBOR_COUNT_OFFSET] = count;
  uint8_t *entry = output + NODE_STATE_FIXED_SIZE;
  for (uint8_t index = 0; index < count; ++index) {
    writeUint16(entry + NODE_STATE_NEIGHBOR_ID_OFFSET, state.neighbors[index].id);
    entry[NODE_STATE_NEIGHBOR_RSSI_OFFSET] = encodeRssi(state.neighbors[index].rssi);
    entry[NODE_STATE_NEIGHBOR_SNR_OFFSET] = encodeSnr(state.neighbors[index].snr);
    entry += NODE_STATE_NEIGHBOR_SIZE;
  }
  return NODE_STATE_FIXED_SIZE + count * NODE_STATE_NEIGHBOR_SIZE;
}

static bool decodeNodeState(const uint8_t *payload, size_t length, NodeState &state) {
  if (length < NODE_STATE_FIXED_SIZE) {
    return false;
  }
  const uint8_t count = payload[NODE_STATE_NEIGHBOR_COUNT_OFFSET];
  if (count > MAXIMUM_NEIGHBORS ||
      length != NODE_STATE_FIXED_SIZE + count * NODE_STATE_NEIGHBOR_SIZE) {
    return false;
  }
  const uint8_t model = payload[NODE_STATE_MODEL_OFFSET];
  const uint8_t vmStatus = payload[NODE_STATE_VM_STATUS_OFFSET];
  state.modelKnown = isKnownBoardModel(model);
  state.model = static_cast<BoardModel>(model);
  state.lastFault = decodeVmStatusFault(vmStatus);
  state.vmFailing = (vmStatus & VM_STATUS_FAILING_BIT) != 0;
  state.version = readUint32(payload + NODE_STATE_VERSION_OFFSET);
  state.available = readUint32(payload + NODE_STATE_AVAILABLE_OFFSET);
  state.transmitted = readUint32(payload + NODE_STATE_TRANSMITTED_OFFSET);
  state.neighborCount = count;
  const uint8_t *entry = payload + NODE_STATE_FIXED_SIZE;
  for (uint8_t index = 0; index < count; ++index) {
    state.neighbors[index].id = readUint16(entry + NODE_STATE_NEIGHBOR_ID_OFFSET);
    state.neighbors[index].rssi = decodeRssi(entry[NODE_STATE_NEIGHBOR_RSSI_OFFSET]);
    state.neighbors[index].snr = decodeSnr(entry[NODE_STATE_NEIGHBOR_SNR_OFFSET]);
    entry += NODE_STATE_NEIGHBOR_SIZE;
  }
  return true;
}

static bool isNodeIdentifier(uint16_t id) { return id != NO_NODE_ID && id != BROADCAST_NODE_ID; }

// Writes the fields that open both bodies and the route. Returns their length.
static size_t encodeRouting(uint16_t number, uint16_t requester, uint16_t node,
                            const StatusRoute &route, uint8_t *output) {
  const uint8_t length = route.length <= MAXIMUM_ROUTE_LENGTH ? route.length : MAXIMUM_ROUTE_LENGTH;
  writeUint16(output + STATUS_NUMBER_OFFSET, number);
  writeUint16(output + STATUS_REQUESTER_OFFSET, requester);
  writeUint16(output + STATUS_NODE_OFFSET, node);
  output[STATUS_ROUTE_LENGTH_OFFSET] = length;
  for (uint8_t index = 0; index < length; ++index) {
    writeUint16(output + STATUS_FIXED_SIZE + index * STATUS_ROUTE_ENTRY_SIZE, route.nodes[index]);
  }
  return STATUS_FIXED_SIZE + length * STATUS_ROUTE_ENTRY_SIZE;
}

// Reads the fields that open both bodies and the route, and checks all of them but the node.
// Returns their length, or 0 when they are not valid.
static size_t decodeRouting(const uint8_t *payload, size_t length, uint16_t &number,
                            uint16_t &requester, uint16_t &node, StatusRoute &route) {
  if (length < STATUS_FIXED_SIZE) {
    return 0;
  }
  const uint8_t routeLength = payload[STATUS_ROUTE_LENGTH_OFFSET];
  const size_t routingSize = STATUS_FIXED_SIZE + routeLength * STATUS_ROUTE_ENTRY_SIZE;
  if (routeLength > MAXIMUM_ROUTE_LENGTH || length < routingSize) {
    return 0;
  }
  number = readUint16(payload + STATUS_NUMBER_OFFSET);
  requester = readUint16(payload + STATUS_REQUESTER_OFFSET);
  node = readUint16(payload + STATUS_NODE_OFFSET);
  if (!isNodeIdentifier(requester) || node == requester) {
    return 0;
  }
  route.length = 0;
  for (uint8_t index = 0; index < routeLength; ++index) {
    const uint16_t entry =
        readUint16(payload + STATUS_FIXED_SIZE + index * STATUS_ROUTE_ENTRY_SIZE);
    if (!isNodeIdentifier(entry) || entry == requester || entry == node ||
        findInRoute(route, entry) != route.length) {
      return 0;
    }
    route.nodes[route.length++] = entry;
  }
  return routingSize;
}

uint8_t findInRoute(const StatusRoute &route, uint16_t node) {
  for (uint8_t index = 0; index < route.length; ++index) {
    if (route.nodes[index] == node) {
      return index;
    }
  }
  return route.length;
}

size_t encodeStatusRequest(const StatusRequestMessage &message, uint8_t *output) {
  return encodeRouting(message.number, message.requester, message.node, message.route, output);
}

size_t encodeStatusReply(const StatusReplyMessage &message, uint8_t *output) {
  const size_t routingSize =
      encodeRouting(message.number, message.requester, message.node, message.route, output);
  return routingSize + encodeNodeState(message.state, output + routingSize);
}

bool decodeStatusRequest(const uint8_t *payload, size_t length, StatusRequestMessage &message) {
  const size_t routingSize = decodeRouting(payload, length, message.number, message.requester,
                                           message.node, message.route);
  return routingSize != 0 && length == routingSize && message.node != NO_NODE_ID;
}

bool decodeStatusReply(const uint8_t *payload, size_t length, StatusReplyMessage &message) {
  const size_t routingSize = decodeRouting(payload, length, message.number, message.requester,
                                           message.node, message.route);
  return routingSize != 0 && isNodeIdentifier(message.node) &&
         decodeNodeState(payload + routingSize, length - routingSize, message.state);
}

} // namespace firmware
