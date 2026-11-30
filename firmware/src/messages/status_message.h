#ifndef J5_STATUS_MESSAGE_H
#define J5_STATUS_MESSAGE_H

#include <stddef.h>
#include <stdint.h>

#include "../protocol/protocol_contract.h"

namespace firmware {

// Bodies of STATUS_REQUEST and STATUS_REPLY (docs/protocol/frame.md and
// docs/adrs/0016-status-request-with-route.md). Their sizes and offsets are in the protocol
// contract.

// The nodes between the requester and a node, in order from the requester. Neither of the two is
// in it, and no node is in it twice.
struct StatusRoute {
  uint8_t length;
  uint16_t nodes[MAXIMUM_ROUTE_LENGTH];
};

struct StatusRequestMessage {
  uint16_t number; // chosen by the requester
  uint16_t requester;
  uint16_t node; // the node that must answer, or BROADCAST_NODE_ID for every node
  // Broadcast request: the nodes that relayed it so far. Directed request: the nodes that relay it.
  StatusRoute route;
};

// How a node hears one of its neighbors, with the resolution of the body.
struct HeardNeighbor {
  uint16_t id;
  int16_t rssi;
  float snr;
};

// The state of a node, as its STATUS_REPLY carries it: what a HELLO announces and what only the
// control panel uses.
struct NodeState {
  bool modelKnown; // false for a model code outside the contract
  BoardModel model;
  VmFault lastFault;  // None as well for a fault code outside the contract
  bool vmFailing;     // the program faulted since the last HELLO of the node
  uint32_t version;   // active version
  uint32_t available; // available version
  uint32_t transmitted;
  uint8_t neighborCount;
  HeardNeighbor neighbors[MAXIMUM_NEIGHBORS];
};

struct StatusReplyMessage {
  uint16_t number; // that of the request
  uint16_t requester;
  uint16_t node;     // the node that answers
  StatusRoute route; // the route of the request: the reply travels it backwards
  NodeState state;
};

// Position of the node in the route, or route.length when the route does not list it.
uint8_t findInRoute(const StatusRoute &route, uint16_t node);

// Both return the body length. A reply writes the code of state.model, the state of the VM as
// the byte vm and at most MAXIMUM_NEIGHBORS neighbors.
size_t encodeStatusRequest(const StatusRequestMessage &message, uint8_t *output);
size_t encodeStatusReply(const StatusReplyMessage &message, uint8_t *output);

// False when the body is shorter than its fixed part, lists more than MAXIMUM_ROUTE_LENGTH nodes,
// has a length that does not match its route, names a requester or a route entry that is not the
// identifier of a node, or lists in the route the requester, the node or the same node twice. A
// request must name as node a node other than the requester or BROADCAST_NODE_ID; a reply, a node
// other than the requester, followed by a state that lists at most MAXIMUM_NEIGHBORS neighbors and
// whose length matches its neighbor count.
bool decodeStatusRequest(const uint8_t *payload, size_t length, StatusRequestMessage &message);
bool decodeStatusReply(const uint8_t *payload, size_t length, StatusReplyMessage &message);

} // namespace firmware

#endif
