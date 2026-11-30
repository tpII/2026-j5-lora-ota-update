#include "status_service.h"

#include <esp_random.h>
#include <math.h>
#include <string.h>

#include "../console/event_fields.h"
#include "../radio/time_on_air.h"
#include "../timing/millisecond_clock.h"

namespace firmware {

// Tag of the frame of a directed request of this node; every other frame of the service has 0.
static constexpr uint8_t DIRECTED_REQUEST_TAG = 1;

static uint32_t randomUpTo(uint32_t maximum) { return esp_random() % (maximum + 1); }

// Time from the start of a directed request on the air until the requester reports status_lost:
// for each hop, the time on air of the request and that of the largest reply for its route, both
// in whole milliseconds, rounded up, plus the margin (docs/protocol/console.md).
static uint32_t statusLossDeadlineMillis(uint8_t hops, uint32_t requestTimeOnAirMicros,
                                         uint32_t replyTimeOnAirMicros) {
  return hops * (roundUpToMillis(requestTimeOnAirMicros) + roundUpToMillis(replyTimeOnAirMicros) +
                 RESPONSE_MARGIN_MS);
}

// The fields model, version, available, vm_fault, vm_failing, tx and neighbors of status_reply.
static void setNodeStateFields(JsonObject event, const NodeState &state) {
  if (state.modelKnown) {
    event["model"] = boardModelName(state.model);
  } else {
    event["model"] = nullptr;
  }
  event["version"] = state.version;
  event["available"] = state.available;
  if (state.lastFault == VmFault::None) {
    event["vm_fault"] = nullptr;
  } else {
    event["vm_fault"] = vmFaultName(state.lastFault);
  }
  event["vm_failing"] = state.vmFailing;
  event["tx"] = state.transmitted;
  JsonArray neighbors = event["neighbors"].to<JsonArray>();
  for (uint8_t index = 0; index < state.neighborCount; ++index) {
    const HeardNeighbor &entry = state.neighbors[index];
    JsonObject neighbor = neighbors.add<JsonObject>();
    setNodeId(neighbor, "id", entry.id);
    neighbor["rssi"] = entry.rssi;
    setSnr(neighbor, "snr", entry.snr);
  }
}

void StatusService::begin(EventSink &events, NeighborTable &neighbors, uint16_t nodeId,
                          uint16_t firstNumber) {
  events_ = &events;
  neighbors_ = &neighbors;
  nodeId_ = nodeId;
  requestCounter_ = firstNumber;
}

size_t StatusService::buildRequest(uint16_t node, const StatusRoute &route,
                                   const RadioSettings &settings, FrameDescription &description,
                                   uint8_t *payload) {
  StatusRequestMessage request{};
  request.number = requestCounter_++;
  request.requester = nodeId_;
  request.node = node;
  request.route = route;
  description.type = MessageType::StatusRequest;
  if (node == BROADCAST_NODE_ID) {
    description.destination = BROADCAST_NODE_ID;
    return encodeStatusRequest(request, payload);
  }
  pending_ = true;
  transmitting_ = false;
  node_ = node;
  number_ = request.number;
  hops_ = static_cast<uint8_t>(route.length + 1);
  // The requester does not know how many neighbors the node lists, so it waits for the largest
  // reply that travels this route.
  replyTimeOnAirMicros_ =
      computeTimeOnAirMicros(FRAME_OVERHEAD + STATUS_FIXED_SIZE +
                                 route.length * STATUS_ROUTE_ENTRY_SIZE + MAXIMUM_NODE_STATE_SIZE,
                             settings);
  description.destination = route.length > 0 ? route.nodes[0] : node;
  description.tag = DIRECTED_REQUEST_TAG;
  return encodeStatusRequest(request, payload);
}

void StatusService::handleRequest(const FrameHeader &header, const StatusRequestMessage &request,
                                  const NodeState &state, bool suspended,
                                  const RadioSettings &settings, uint32_t nowMillis) {
  const bool broadcast = header.destination == BROADCAST_NODE_ID;
  // Not handled: a request of this node that another node relayed, one whose frame and body
  // disagree on who must answer, and any request while the node is suspended.
  if (request.requester == nodeId_ || broadcast != (request.node == BROADCAST_NODE_ID) ||
      suspended) {
    return;
  }
  const uint8_t position = findInRoute(request.route, nodeId_);
  if (!broadcast) {
    if (request.node == nodeId_) {
      scheduleReply(request, state, false, settings, nowMillis);
    } else if (position != request.route.length) {
      const uint16_t next =
          position + 1 < request.route.length ? request.route.nodes[position + 1] : request.node;
      if (StatusFrame *frame = scheduleFrame(MessageType::StatusRequest, next, 0, nowMillis)) {
        frame->length = encodeStatusRequest(request, frame->body);
      }
    }
    return;
  }
  if (position != request.route.length || !rememberRequest(request.requester, request.number)) {
    return;
  }
  scheduleReply(request, state, true, settings, nowMillis);
  if (request.route.length < MAXIMUM_ROUTE_LENGTH) {
    const uint32_t maximumWaitMillis =
        STATUS_RELAY_DELAY_TIMES_ON_AIR *
        computeTimeOnAirMicros(FRAME_OVERHEAD + MAXIMUM_STATUS_REQUEST_SIZE, settings) / 1000;
    if (StatusFrame *frame = scheduleFrame(MessageType::StatusRequest, BROADCAST_NODE_ID,
                                           randomUpTo(maximumWaitMillis), nowMillis)) {
      StatusRequestMessage relayed = request;
      relayed.route.nodes[relayed.route.length++] = nodeId_;
      frame->length = encodeStatusRequest(relayed, frame->body);
    }
  }
}

void StatusService::handleReply(const FrameHeader &header, const StatusReplyMessage &reply,
                                const uint8_t *payload, size_t length, const ReceivedFrame &frame,
                                bool suspended, uint32_t nowMillis) {
  if (header.destination != nodeId_) {
    return;
  }
  if (reply.requester != nodeId_) {
    const uint8_t position = findInRoute(reply.route, nodeId_);
    if (suspended || position == reply.route.length || length > MAXIMUM_STATUS_REPLY_SIZE) {
      return;
    }
    const uint16_t previous = position > 0 ? reply.route.nodes[position - 1] : reply.requester;
    if (StatusFrame *relayed = scheduleFrame(MessageType::StatusReply, previous, 0, nowMillis)) {
      relayed->length = length;
      memcpy(relayed->body, payload, length);
    }
    return;
  }

  const bool answersPending =
      pending_ && transmitting_ && reply.node == node_ && reply.number == number_;
  JsonObject event = events_->beginEvent(ConsoleEvent::StatusReply);
  setNodeId(event, "src", reply.node);
  event["n"] = reply.number;
  JsonArray route = event["route"].to<JsonArray>();
  for (uint8_t index = 0; index < reply.route.length; ++index) {
    addNodeId(route, reply.route.nodes[index]);
  }
  if (answersPending) {
    event["rtt"] = frame.receivedAtMicros - startMicros_;
  } else {
    event["rtt"] = nullptr;
  }
  setNodeStateFields(event, reply.state);
  events_->writeEvent();
  events_->debug("status %04X %u hops", reply.node, reply.route.length + 1);
  if (answersPending) {
    pending_ = false;
  }
}

bool StatusService::takeDueFrame(uint32_t nowMillis, StatusFrame &frame) {
  WaitingFrame *first = nullptr;
  for (WaitingFrame &waiting : frames_) {
    if (waiting.used && hasReached(nowMillis, waiting.dueMillis) &&
        (first == nullptr || isEarlier(waiting.dueMillis, first->dueMillis))) {
      first = &waiting;
    }
  }
  if (first == nullptr) {
    return false;
  }
  frame = first->frame;
  first->used = false;
  return true;
}

void StatusService::discardFrames() {
  for (WaitingFrame &waiting : frames_) {
    waiting.used = false;
  }
}

void StatusService::onTransmitStarted(const FrameDescription &frame, const TransmitTiming &timing) {
  if (frame.tag != DIRECTED_REQUEST_TAG || !pending_) {
    return;
  }
  transmitting_ = true;
  startMicros_ = timing.startMicros;
  startMillis_ = timing.nowMillis;
  timeoutMillis_ =
      statusLossDeadlineMillis(hops_, timing.calculatedTimeOnAirMicros, replyTimeOnAirMicros_);
}

void StatusService::onTransmitFailed(const FrameDescription &frame) {
  if (frame.tag == DIRECTED_REQUEST_TAG) {
    pending_ = false;
  }
}

void StatusService::poll(uint32_t nowMillis) {
  if (!pending_ || !transmitting_ || nowMillis - startMillis_ < timeoutMillis_) {
    return;
  }
  JsonObject event = events_->beginEvent(ConsoleEvent::StatusLost);
  setNodeId(event, "dst", node_);
  event["n"] = number_;
  event["hops"] = hops_;
  event["timeout"] = timeoutMillis_;
  events_->writeEvent();
  events_->debug("status %04X lost", node_);
  pending_ = false;
}

bool StatusService::rememberRequest(uint16_t requester, uint16_t number) {
  for (const HandledRequest &handled : handled_) {
    if (handled.used && handled.requester == requester && handled.number == number) {
      return false;
    }
  }
  handled_[nextHandled_] = HandledRequest{requester, number, true};
  nextHandled_ = (nextHandled_ + 1) % STATUS_REMEMBERED_REQUESTS;
  return true;
}

StatusFrame *StatusService::scheduleFrame(MessageType type, uint16_t destination,
                                          uint32_t waitMillis, uint32_t nowMillis) {
  for (WaitingFrame &waiting : frames_) {
    if (!waiting.used) {
      waiting.used = true;
      waiting.dueMillis = nowMillis + waitMillis;
      waiting.frame.type = type;
      waiting.frame.destination = destination;
      waiting.frame.length = 0;
      return &waiting.frame;
    }
  }
  return nullptr;
}

void StatusService::scheduleReply(const StatusRequestMessage &request, const NodeState &state,
                                  bool delayed, const RadioSettings &settings, uint32_t nowMillis) {
  StatusReplyMessage reply{};
  reply.number = request.number;
  reply.requester = request.requester;
  reply.node = nodeId_;
  reply.route = request.route;
  reply.state = state;
  reply.state.neighborCount = 0;
  for (const Neighbor &neighbor : neighbors_->neighbors(nowMillis)) {
    HeardNeighbor &entry = reply.state.neighbors[reply.state.neighborCount++];
    entry.id = neighbor.id;
    entry.rssi = static_cast<int16_t>(lroundf(neighbor.rssi));
    entry.snr = neighbor.snr;
  }
  uint8_t body[MAXIMUM_STATUS_REPLY_SIZE];
  const size_t length = encodeStatusReply(reply, body);
  uint32_t waitMillis = 0;
  if (delayed) {
    // Every neighbor of this node may answer the same request at the same time.
    const uint32_t maximumWaitMillis =
        STATUS_REPLY_DELAY_TIMES_ON_AIR * (reply.state.neighborCount + 1) *
        computeTimeOnAirMicros(FRAME_OVERHEAD + length, settings) / 1000;
    waitMillis = randomUpTo(maximumWaitMillis);
  }
  // The reply travels the route backwards: first to the node that relayed the request last.
  const uint16_t previous =
      request.route.length > 0 ? request.route.nodes[request.route.length - 1] : request.requester;
  if (StatusFrame *frame =
          scheduleFrame(MessageType::StatusReply, previous, waitMillis, nowMillis)) {
    frame->length = length;
    memcpy(frame->body, body, length);
  }
}

} // namespace firmware
