#ifndef J5_STATUS_SERVICE_H
#define J5_STATUS_SERVICE_H

#include <stddef.h>
#include <stdint.h>

#include "../console/event_sink.h"
#include "../messages/status_message.h"
#include "../network/frame.h"
#include "../network/neighbor_table.h"
#include "../network/transmit_queue.h"
#include "../protocol/protocol_contract.h"
#include "../radio/radio_settings.h"
#include "../radio/received_frame.h"

namespace firmware {

// A STATUS_REQUEST or a STATUS_REPLY that the node relays or sends once its wait ends.
struct StatusFrame {
  MessageType type;
  uint16_t destination;
  size_t length;
  uint8_t body[MAXIMUM_STATUS_REPLY_SIZE];
};

// The status requests (docs/protocol/frame.md, "Pedido de estado", and
// docs/adrs/0016-status-request-with-route.md): the requests of this node, of which the directed
// one waits for its reply until a deadline, the requests of other nodes, which it relays and
// answers, and the replies on their way to their requester, which it relays. A request carries
// the route it travels and a reply travels that route backwards, so the node keeps no route: only
// the broadcast requests it already handled, to handle each of them once, and the frames that wait
// to leave. It hears the transmissions of its directed requests as FrameOwner::Status, and emits
// status_reply and status_lost. When a frame that waits leaves, given the runs, the holds and the
// bursts, is the rule of NodeServices.
class StatusService : public TransmitListener {
public:
  // nodeId is that of the node, and firstNumber numbers its first request: a node that restarts
  // must not repeat the numbers that the other nodes still remember.
  void begin(EventSink &events, NeighborTable &neighbors, uint16_t nodeId, uint16_t firstNumber);

  // A directed request of this node waits for its reply.
  bool isRequestPending() const { return pending_; }

  // Writes the body of a request of this node and describes it: to every node when node is
  // BROADCAST_NODE_ID, or else to the node through the route. A directed request waits for its
  // reply from the moment it starts transmitting, with the settings of the radio that sends it;
  // if the queue refuses it, the service hears that it failed and forgets it.
  size_t buildRequest(uint16_t node, const StatusRoute &route, const RadioSettings &settings,
                      FrameDescription &description, uint8_t *payload);

  // A request addressed to this node or to every node. A broadcast one that is new waits to be
  // relayed with this node at the end of its route, and a reply waits too; the node that a
  // directed one names answers it and the others relay it along its route, all of them at once.
  // state is that of this node, without its neighbors, which the service lists from the table. A
  // suspended node neither relays nor answers.
  void handleRequest(const FrameHeader &header, const StatusRequestMessage &request,
                     const NodeState &state, bool suspended, const RadioSettings &settings,
                     uint32_t nowMillis);
  // A reply addressed to this node: emits status_reply when this node is its requester, or else
  // relays it at once, byte for byte, to the node before this one in its route. A suspended node
  // does not relay.
  void handleReply(const FrameHeader &header, const StatusReplyMessage &reply,
                   const uint8_t *payload, size_t length, const ReceivedFrame &frame,
                   bool suspended, uint32_t nowMillis);

  // Takes the frame whose wait ended first. Returns false when no wait has ended.
  bool takeDueFrame(uint32_t nowMillis, StatusFrame &frame);
  // Drops every frame that waits, as a run or a hold asks.
  void discardFrames();

  // A directed request starts its deadline once it is on the air.
  void onTransmitStarted(const FrameDescription &frame, const TransmitTiming &timing) override;
  void onTransmitFailed(const FrameDescription &frame) override;

  // Emits status_lost when the deadline of the directed request has passed.
  void poll(uint32_t nowMillis);

private:
  struct WaitingFrame {
    StatusFrame frame;
    uint32_t dueMillis;
    bool used;
  };
  struct HandledRequest {
    uint16_t requester;
    uint16_t number;
    bool used;
  };

  // False for a broadcast request that the node already handled; otherwise it remembers it.
  bool rememberRequest(uint16_t requester, uint16_t number);
  // A place for a frame that leaves after the wait, or nullptr when every place is taken.
  StatusFrame *scheduleFrame(MessageType type, uint16_t destination, uint32_t waitMillis,
                             uint32_t nowMillis);
  void scheduleReply(const StatusRequestMessage &request, const NodeState &state, bool delayed,
                     const RadioSettings &settings, uint32_t nowMillis);

  EventSink *events_ = nullptr;
  NeighborTable *neighbors_ = nullptr;
  uint16_t nodeId_ = NO_NODE_ID;
  uint16_t requestCounter_ = 0;
  WaitingFrame frames_[STATUS_PENDING_FRAMES] = {};
  HandledRequest handled_[STATUS_REMEMBERED_REQUESTS] = {};
  size_t nextHandled_ = 0;

  // The directed request of this node that waits for its reply.
  bool pending_ = false;
  bool transmitting_ = false;
  uint16_t node_ = NO_NODE_ID;
  uint16_t number_ = 0;
  uint8_t hops_ = 0;
  uint32_t replyTimeOnAirMicros_ = 0;
  int64_t startMicros_ = 0;
  uint32_t startMillis_ = 0;
  uint32_t timeoutMillis_ = 0;
};

} // namespace firmware

#endif
