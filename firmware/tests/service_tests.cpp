// Host tests of the services, the activation controller and the events of the node: what each one
// decides and the exact console lines it writes.

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <initializer_list>
#include <string>
#include <vector>

#include "application/console_commands.h"
#include "application/node_events.h"
#include "application/node_services.h"
#include "configuration.h"
#include "console/event_sink.h"
#include "console_line_recorder.h"
#include "encoding/hex_codec.h"
#include "generated_test_vectors.h"
#include "host_test_harness.h"
#include "messages/echo_message.h"
#include "messages/hello_message.h"
#include "messages/status_message.h"
#include "messages/test_message.h"
#include "network/neighbor_table.h"
#include "radio/time_on_air.h"
#include "services/activation_controller.h"
#include "services/echo_service.h"
#include "services/presence_service.h"
#include "services/status_service.h"
#include "services/test_run_service.h"
#include "signed_image_builder.h"
#include "simulated_network.h"

using namespace firmware;

static constexpr uint16_t OWN_NODE_ID = 0x1A2B;

static ReceivedFrame receivedFrame(float rssi, float snr, float frequencyError = 0.0f,
                                   int64_t receivedAtMicros = 0, size_t length = 24) {
  ReceivedFrame frame{};
  frame.length = length;
  frame.rssi = rssi;
  frame.snr = snr;
  frame.frequencyError = frequencyError;
  frame.integrityVerified = true;
  frame.receivedAtMicros = receivedAtMicros;
  return frame;
}

static FrameHeader frameHeader(MessageType type, uint16_t source, uint16_t destination,
                               uint8_t epoch, uint16_t sequence) {
  return FrameHeader{static_cast<uint8_t>(type), source, destination, epoch, sequence};
}

// ---------------------------------------------------------------------------------------------
// Event sink

J5_HOST_TEST(testEventSinkLines) {
  RecordingConsole console;
  EventSink &events = console.events;
  console.output.millis = 4242;
  events.error("radio", ErrorReason::RadioFailure, "apply", -2);
  events.error("status", ErrorReason::Usage, "status");
  events.error("frobnicate", ErrorReason::UnknownCommand);
  CHECK(
      console.output.text() ==
      R"({"t":4242,"ev":"error","cmd":"radio","reason":"radio_failure","detail":"apply","code":-2})"
      "\nerror radio radio_failure\n"
      R"({"t":4242,"ev":"error","cmd":"status","reason":"usage","detail":"status"})"
      "\nerror status usage\n"
      R"({"t":4242,"ev":"error","cmd":"frobnicate","reason":"unknown_command"})"
      "\nerror frobnicate unknown_command");
  // Debug text goes to the OLED too; writeText only to the console, and never as an event.
  CHECK(console.output.displayText() ==
        "error radio radio_failure\nerror status usage\nerror frobnicate unknown_command");
  console.clear();
  events.writeText("commands:");
  events.writeText("{not an event}");
  events.debug("%s", "{not an event either}");
  CHECK(console.output.text() == "commands:" && console.output.displayLines.size() == 1);
  // Debug text longer than the OLED buffer is cut.
  console.clear();
  events.debug("%s", std::string(100, 'x').c_str());
  CHECK(console.output.text() == std::string(EventSink::DEBUG_TEXT_CAPACITY - 1, 'x'));

  // An event that does not fit the line buffer is dropped and counted.
  console.clear();
  static uint8_t bytes[EVENT_LINE_CAPACITY / 2] = {};
  JsonObject event = events.beginEvent(ConsoleEvent::Program);
  event["version"] = 1;
  event["size"] = sizeof(bytes);
  events.writeEvent("code", bytes, sizeof(bytes));
  CHECK(console.output.lines.empty() && events.droppedLineCount() == 1);
  event = events.beginEvent(ConsoleEvent::Program);
  event["version"] = 1;
  event["size"] = 3;
  events.writeEvent("code", bytes, 3);
  CHECK(console.output.text() ==
        R"({"t":4242,"ev":"program","version":1,"size":3,"code":"000000"})");
}

// Counts the lines that a transport with a full buffer drops.
class FullTransportOutput : public EventOutput {
public:
  uint32_t eventMillis() const override { return 0; }
  uint8_t writeLine(const char *, size_t) override { return 2; }
  void showDebugText(const char *) override {}
};

J5_HOST_TEST(testEventSinkDroppedLines) {
  FullTransportOutput output;
  EventSink events;
  events.begin(output);
  events.debug("one");
  events.beginEvent(ConsoleEvent::Radio);
  events.writeEvent();
  CHECK(events.droppedLineCount() == 4);
}

// ---------------------------------------------------------------------------------------------
// Events of the node

J5_HOST_TEST(testNodeEvents) {
  RecordingConsole console;
  EventSink &events = console.events;
  console.output.millis = 12;

  writeBootEvent(events, 0x3A7F, BoardModel::HeltecV2, 3);
  CHECK(console.output.text() == std::string(R"({"t":12,"ev":"boot","id":"3A7F","model":"V2",)") +
                                     R"("epoch":3,"firmware":")" + FIRMWARE_VERSION +
                                     R"(","protocol":4,"key":"default","operator_key":"default"})");
  console.clear();

  writeStatusEvent(events, 0x3A7F, BoardModel::HeltecV43, 3, NodeCounters{10, 20, 1, 200000});
  writeRadioEvent(events, defaultRadioSettings(), 4, BoardModel::HeltecV2);
  RadioSettings settings = defaultRadioSettings();
  settings.frequencyMhz = 923.3f;
  settings.spreadingFactor = 9;
  settings.bandwidthKhz = 125;
  settings.transmitPowerDbm = 26;
  settings.lowNoiseAmplifierEnabled = true;
  writeRadioEvent(events, settings, 19, BoardModel::HeltecV43);
  writeWifiEvent(events, true, "J5-3A7F", 1, 2);
  writeWifiEvent(events, false, "J5-3A7F", 1, 0);
  CHECK(console.output.text() ==
        R"({"t":12,"ev":"status","id":"3A7F","model":"V4.3","epoch":3,"tx":10,"rx":20,)"
        R"("dropped":1,"heap":200000})"
        "\n"
        R"({"t":12,"ev":"radio","freq":915.9,"sf":7,"bw":500,"cr":5,"preamble":8,"sync":18,)"
        R"("power":4,"chip":4,"lna":null})"
        "\n"
        R"({"t":12,"ev":"radio","freq":923.3,"sf":9,"bw":125,"cr":5,"preamble":8,"sync":18,)"
        R"("power":26,"chip":19,"lna":"on"})"
        "\n"
        R"({"t":12,"ev":"wifi","state":"on","ssid":"J5-3A7F","channel":1,"clients":2})"
        "\n"
        R"({"t":12,"ev":"wifi","state":"off","ssid":"J5-3A7F","channel":1,"clients":0})");
  console.clear();

  FrameDescription description{};
  description.destination = BROADCAST_NODE_ID;
  description.sequence = 5;
  description.run = 1;
  description.index = 2;
  description.version = 7;
  const TransmitTiming timing{1000, 5000, 6040, 1030};
  const MessageType types[] = {MessageType::Hello, MessageType::EchoRequest, MessageType::EchoReply,
                               MessageType::Test,  MessageType::Fragment,    MessageType::Report};
  for (MessageType type : types) {
    description.type = type;
    writeTransmissionEvent(events, description, 40, timing);
  }
  const std::string common = R"("dst":"FFFF","seq":5,"size":40,"toa":1040,"toa_calc":1030)";
  CHECK(console.output.text() == R"({"t":12,"ev":"tx","type":"hello",)" + common +
                                     "}\n"
                                     R"({"t":12,"ev":"tx","type":"echo_request",)" +
                                     common +
                                     "}\n"
                                     R"({"t":12,"ev":"tx","type":"echo_reply",)" +
                                     common +
                                     "}\n"
                                     R"({"t":12,"ev":"tx","type":"test",)" +
                                     common +
                                     R"(,"run":1,"index":2})"
                                     "\n"
                                     R"({"t":12,"ev":"tx","type":"fragment",)" +
                                     common +
                                     R"(,"version":7,"index":2})"
                                     "\n"
                                     R"({"t":12,"ev":"tx","type":"report",)" +
                                     common + R"(,"version":7})");
  console.clear();

  const ReceivedFrame frame = receivedFrame(-100.5f, -7.25f, 0.0f, 0, 30);
  writeDropEvent(events, DropReason::Crc, frame);
  writeDropEvent(events, DropReason::Body, frame);
  const FrameHeader header = frameHeader(MessageType::Hello, 0x3A7F, BROADCAST_NODE_ID, 2, 9);
  writeDuplicateEvent(events, header, MessageType::Hello);
  writeIdConflictEvent(events, header, receivedFrame(-40.0f, 10.0f));
  CHECK(console.output.text() ==
        R"({"t":12,"ev":"drop","reason":"crc","size":30,"rssi":-100.5,"snr":-7.25})"
        "\n"
        R"({"t":12,"ev":"drop","reason":"body","size":30,"rssi":-100.5,"snr":-7.25})"
        "\n"
        R"({"t":12,"ev":"duplicate","src":"3A7F","epoch":2,"seq":9,"type":"hello"})"
        "\n"
        R"({"t":12,"ev":"id_conflict","epoch":2,"seq":9,"rssi":-40,"snr":10})"
        "\nid conflict");
}

// ---------------------------------------------------------------------------------------------
// Presence

// Records the HELLO messages of the neighbors that presence passes on.
class RecordingHelloListener : public HelloListener {
public:
  std::vector<std::string> hellos;

  void onNeighborHello(uint16_t source, const AnnouncedState &announced,
                       uint32_t nowMillis) override {
    char text[48];
    std::snprintf(text, sizeof(text), "%04X v%u at %u", source,
                  static_cast<unsigned>(announced.version), static_cast<unsigned>(nowMillis));
    hellos.push_back(text);
  }
};

// A presence service with its console, its neighbor table and its listener.
struct PresenceNode {
  RecordingConsole console;
  NeighborTable neighbors;
  RecordingHelloListener listener;
  PresenceService presence;

  PresenceNode() { presence.begin(console.events, neighbors, listener, 0); }
};

static HelloMessage neighborHello() { return HelloMessage{AnnouncedState{3, 4}}; }

J5_HOST_TEST(testPresenceHelloEvents) {
  PresenceNode node;
  RecordingConsole &console = node.console;
  NeighborTable &neighbors = node.neighbors;
  PresenceService &presence = node.presence;

  console.output.millis = 1000;
  const FrameHeader header = frameHeader(MessageType::Hello, 0x3A7F, BROADCAST_NODE_ID, 2, 17);
  presence.handleHello(header, neighborHello(), receivedFrame(-71.5f, 6.25f, 1234.6f), 1000);
  CHECK(console.output.text() ==
        R"({"t":1000,"ev":"hello","src":"3A7F","epoch":2,"seq":17,"version":3,"available":4,)"
        R"("rssi":-71.5,"snr":6.25,"ferr":1235})"
        "\nhello 3A7F -72 dBm");
  // The listener hears the HELLO after its event.
  CHECK(node.listener.hellos.size() == 1 && node.listener.hellos[0] == "3A7F v3 at 1000");
  CHECK(neighbors.neighbors(1000).size() == 1);
  CHECK(neighbors.neighbors(1000).begin()->announced.version == 3);

  // The neighbor events of status carry what the last HELLO announced; a neighbor heard only
  // through other frames has announced nothing yet.
  neighbors.recordFrame(0x00F4, -90.0f, 1.0f, 2000);
  console.clear();
  console.output.millis = 3500;
  presence.reportNeighbors(3500);
  CHECK(console.output.text() ==
        R"({"t":3500,"ev":"neighbor","id":"3A7F","version":3,"available":4,"rssi":-71.5,)"
        R"("snr":6.25,"age":2500})"
        "\n"
        R"({"t":3500,"ev":"neighbor","id":"00F4","version":null,"available":null,"rssi":-90,)"
        R"("snr":1,"age":1500})");

  // The HELLO of the node carries its versions and nothing about its neighbors.
  const AnnouncedState own{1, 2};
  FrameDescription description{};
  uint8_t payload[MAXIMUM_PAYLOAD_SIZE];
  const size_t length = presence.buildHello(own, 4000, description, payload);
  CHECK(description.type == MessageType::Hello && description.destination == BROADCAST_NODE_ID);
  HelloMessage sent{};
  CHECK(length == HELLO_SIZE && decodeHello(payload, length, sent));
  CHECK(sent.announced.version == 1 && sent.announced.available == 2);
}

// The hold of the HELLO messages, on a node connected as on the board.
J5_HOST_TEST(testPresenceHold) {
  SimulatedNode node(OWN_NODE_ID);
  SimulatedMedium medium{&node};
  RecordingConsole &console = node.console;
  NodeServices &services = node.services;
  PresenceService &presence = services.presence;

  console.output.millis = 5000;
  presence.hold(60000, 5000);
  CHECK(console.output.text() == R"({"t":5000,"ev":"presence","state":"off","remaining":60})"
                                 "\nhello off");
  CHECK(services.isSuspended() && !services.isHelloDue(10000));

  // Status reports whole seconds, rounded up.
  console.clear();
  console.output.millis = 35001;
  presence.reportPresence(35001);
  CHECK(console.output.text() == R"({"t":35001,"ev":"presence","state":"off","remaining":30})");

  console.clear();
  presence.poll(64999);
  CHECK(console.output.lines.empty() && services.isSuspended());
  console.output.millis = 65000;
  presence.poll(65000);
  CHECK(console.output.text() == R"({"t":65000,"ev":"presence","state":"on","remaining":null})"
                                 "\nhello on (hold expired)");
  CHECK(!services.isSuspended());
  // The first HELLO comes after the same delay as at boot.
  CHECK(!services.isHelloDue(65000 + FIRST_HELLO_MINIMUM_DELAY_MS - 1));
  CHECK(services.isHelloDue(65000 + FIRST_HELLO_MAXIMUM_DELAY_MS));

  // presence on answers even without a hold.
  console.clear();
  console.output.millis = 70000;
  presence.release(70000);
  CHECK(console.output.text() == R"({"t":70000,"ev":"presence","state":"on","remaining":null})"
                                 "\nhello on");
  presence.hold(1000, 80000);
  presence.release(80500);
  CHECK(!services.isSuspended() && !services.isHelloDue(80500));

  // A run that ends during a hold does not bring the HELLO back.
  console.output.millis = 90000;
  presence.hold(60000, 90000);
  services.runs.startSending(1, MINIMUM_TEST_SIZE, 0, 90000);
  CHECK(medium.transmit(node, 90000)->description.type == MessageType::Test);
  CHECK(!services.runs.isActive() && services.isSuspended());
  CHECK(!services.isHelloDue(90000 + FIRST_HELLO_MAXIMUM_DELAY_MS));
  CHECK(medium.transmit(node, 90000 + FIRST_HELLO_MAXIMUM_DELAY_MS) == nullptr);
}

// ---------------------------------------------------------------------------------------------
// Echo

J5_HOST_TEST(testEchoRequester) {
  RecordingConsole console;
  EchoService echo;
  echo.begin(console.events);
  FrameDescription request{};
  uint8_t payload[MAXIMUM_PAYLOAD_SIZE];

  CHECK(echo.buildRequest(0x00F4, 16, request, payload) == 16);
  CHECK(request.type == MessageType::EchoRequest && request.destination == 0x00F4);
  EchoRequestMessage sent{};
  CHECK(decodeEchoRequest(payload, 16, sent) && sent.number == 1 && sent.size == 16);
  // A request that waits in the queue does not expire, however long it waits.
  CHECK(echo.isPending());
  echo.poll(1000000);
  CHECK(console.output.lines.empty() && echo.isPending());

  // 18 ms on air: the reply has echoLossDeadlineMillis() from the start of the request.
  const uint32_t deadline = echoLossDeadlineMillis(18000);
  echo.onTransmitStarted(request, TransmitTiming{1002, 5000000, 0, 18000});
  const FrameHeader header = frameHeader(MessageType::EchoReply, 0x00F4, OWN_NODE_ID, 1, 9);
  const ReceivedFrame frame = receivedFrame(-79.5f, 8.5f, 0.0f, 5040500);
  echo.handleReply(header, EchoReplyMessage{2, -80.5f, 7.75f, 16}, frame);
  echo.handleReply(frameHeader(MessageType::EchoReply, 0x3A7F, OWN_NODE_ID, 1, 9),
                   EchoReplyMessage{1, -80.5f, 7.75f, 16}, frame);
  echo.poll(1002 + deadline - 1);
  CHECK(console.output.lines.empty());
  console.output.millis = 1042;
  echo.handleReply(header, EchoReplyMessage{1, -80.5f, 7.75f, 16}, frame);
  CHECK(console.output.text() ==
        R"({"t":1042,"ev":"echo","dst":"00F4","n":1,"size":16,"rtt":40500,"rssi":-79.5,)"
        R"("snr":8.5,"remote_rssi":-80.5,"remote_snr":7.75})"
        "\necho 00F4 40.5 ms");
  CHECK(!echo.isPending());

  // A lost reply, with a deadline past the wrap of millis().
  console.clear();
  echo.buildRequest(0x00F4, 16, request, payload);
  const uint32_t beforeWrap = 0xFFFFFF00u;
  const uint32_t lostMillis = beforeWrap + deadline;
  CHECK(lostMillis < beforeWrap);
  echo.onTransmitStarted(request, TransmitTiming{beforeWrap, 0, 0, 18000});
  echo.poll(0xFFFFFFFFu);
  echo.poll(lostMillis - 1);
  CHECK(console.output.lines.empty());
  console.output.millis = lostMillis;
  echo.poll(lostMillis);
  CHECK(console.output.text() == R"({"t":)" + std::to_string(lostMillis) +
                                     R"(,"ev":"echo_lost","dst":"00F4","n":2,"size":16,)"
                                     R"("timeout":)" +
                                     std::to_string(deadline) + "}\necho 00F4 lost");
  CHECK(!echo.isPending());

  // A request that does not go out leaves no echo pending.
  echo.buildRequest(0x00F4, 16, request, payload);
  echo.onTransmitFailed(request);
  CHECK(!echo.isPending());
}

J5_HOST_TEST(testEchoResponder) {
  RecordingConsole console;
  EchoService echo;
  echo.begin(console.events);
  FrameDescription reply{};
  uint8_t payload[MAXIMUM_PAYLOAD_SIZE];
  const FrameHeader header = frameHeader(MessageType::EchoRequest, 0x3A7F, OWN_NODE_ID, 1, 4);
  // The reply has the length of the request and tells how the request arrived.
  CHECK(echo.buildReply(header, EchoRequestMessage{7, 32}, receivedFrame(-60.5f, 9.25f), reply,
                        payload) == 32);
  CHECK(reply.type == MessageType::EchoReply && reply.destination == 0x3A7F);
  EchoReplyMessage sent{};
  CHECK(decodeEchoReply(payload, 32, sent) && sent.number == 7 && sent.snr == 9.25f);
  CHECK(console.output.lines.empty());

  // echo_served once the reply is on the air, never for a reply that did not go out.
  echo.onTransmitFailed(reply);
  echo.onTransmitStarted(reply, TransmitTiming{2400, 0, 0, 30000});
  CHECK(console.output.lines.empty() && !echo.isPending());

  // Each reply keeps its own request, even when they go out in another order, as priority frames
  // do in the queue.
  FrameDescription first{};
  FrameDescription second{};
  echo.buildReply(header, EchoRequestMessage{7, 32}, receivedFrame(-60.5f, 9.25f), first, payload);
  echo.buildReply(frameHeader(MessageType::EchoRequest, 0x00F4, OWN_NODE_ID, 1, 5),
                  EchoRequestMessage{8, 16}, receivedFrame(-90.0f, -2.0f), second, payload);
  console.output.millis = 2500;
  echo.onTransmitStarted(second, TransmitTiming{2500, 0, 0, 30000});
  echo.onTransmitStarted(first, TransmitTiming{2500, 0, 0, 30000});
  CHECK(console.output.text() ==
        R"({"t":2500,"ev":"echo_served","src":"00F4","n":8,"size":16,"rssi":-90,"snr":-2})"
        "\n"
        R"({"t":2500,"ev":"echo_served","src":"3A7F","n":7,"size":32,"rssi":-60.5,"snr":9.25})");
  CHECK(!echo.isPending());
  // A reply that the queue reports twice is served once.
  console.clear();
  echo.onTransmitStarted(first, TransmitTiming{2600, 0, 0, 30000});
  CHECK(console.output.lines.empty());
}

// ---------------------------------------------------------------------------------------------
// Status requests

static StatusRoute routeOf(std::initializer_list<uint16_t> nodes) {
  StatusRoute route{};
  for (const uint16_t node : nodes) {
    route.nodes[route.length++] = node;
  }
  return route;
}

static std::string routeText(const StatusRoute &route) {
  std::string text;
  for (uint8_t index = 0; index < route.length; ++index) {
    char node[8];
    std::snprintf(node, sizeof(node), "%s%04X", index == 0 ? "" : ",", route.nodes[index]);
    text += node;
  }
  return text.empty() ? "-" : text;
}

// A frame of the status service as "<type> to <destination>: n <number> of <requester>, node
// <node>, route <route>".
static std::string describeStatusFrame(const StatusFrame &frame) {
  StatusRequestMessage request{};
  StatusReplyMessage reply{};
  char text[96];
  if (frame.type == MessageType::StatusRequest &&
      decodeStatusRequest(frame.body, frame.length, request)) {
    std::snprintf(text, sizeof(text), "request to %04X: n %u of %04X, node %04X, route %s",
                  frame.destination, request.number, request.requester, request.node,
                  routeText(request.route).c_str());
    return text;
  }
  if (frame.type == MessageType::StatusReply &&
      decodeStatusReply(frame.body, frame.length, reply)) {
    std::snprintf(text, sizeof(text), "reply to %04X: n %u of %04X, node %04X, route %s",
                  frame.destination, reply.number, reply.requester, reply.node,
                  routeText(reply.route).c_str());
    return text;
  }
  return "invalid";
}

// The frames of the service whose wait ended by nowMillis, described and sorted.
static std::vector<std::string> takeStatusFrames(StatusService &status, uint32_t nowMillis) {
  std::vector<std::string> frames;
  StatusFrame frame{};
  while (status.takeDueFrame(nowMillis, frame)) {
    frames.push_back(describeStatusFrame(frame));
  }
  std::sort(frames.begin(), frames.end());
  return frames;
}

static NodeState nodeStateWithVersions(uint32_t version, uint32_t available) {
  NodeState state{};
  state.modelKnown = true;
  state.model = BoardModel::HeltecV43;
  state.version = version;
  state.available = available;
  state.transmitted = 12;
  return state;
}

// A request to every node: each node relays it once, with itself at the end of the route, and
// answers it, both after a random wait.
J5_HOST_TEST(testStatusBroadcastRequest) {
  RecordingConsole console;
  NeighborTable neighbors;
  StatusService status;
  status.begin(console.events, neighbors, OWN_NODE_ID, 100);
  const RadioSettings settings = defaultRadioSettings();
  const NodeState state = nodeStateWithVersions(7, 9);
  neighbors.recordFrame(0x00F4, -71.2f, 9.5f, 900);
  const uint32_t now = 1000;
  const uint32_t relayWait =
      STATUS_RELAY_DELAY_TIMES_ON_AIR *
      computeTimeOnAirMicros(FRAME_OVERHEAD + MAXIMUM_STATUS_REQUEST_SIZE, settings) / 1000;
  // The reply of a node with one neighbor and one node in its route.
  const size_t replyLength = STATUS_FIXED_SIZE + STATUS_ROUTE_ENTRY_SIZE + NODE_STATE_FIXED_SIZE +
                             NODE_STATE_NEIGHBOR_SIZE;
  const uint32_t replyWait = STATUS_REPLY_DELAY_TIMES_ON_AIR * 2 *
                             computeTimeOnAirMicros(FRAME_OVERHEAD + replyLength, settings) / 1000;
  const uint32_t later = now + relayWait + replyWait;
  const auto request = [&](uint16_t number, uint16_t sender, const StatusRoute &route,
                           bool suspended = false, uint16_t requester = 0x3A7F) {
    status.handleRequest(
        frameHeader(MessageType::StatusRequest, sender, BROADCAST_NODE_ID, 1, number),
        StatusRequestMessage{number, requester, BROADCAST_NODE_ID, route}, state, suspended,
        settings, now);
  };

  // From the requester itself: the node answers it straight, because its HELLO does not carry
  // its state, and relays the request.
  request(7, 0x3A7F, routeOf({}));
  StatusFrame frame{};
  CHECK(!status.takeDueFrame(now - 1, frame));
  CHECK(takeStatusFrames(status, later) ==
        (std::vector<std::string>{"reply to 3A7F: n 7 of 3A7F, node 1A2B, route -",
                                  "request to FFFF: n 7 of 3A7F, node FFFF, route 1A2B"}));
  // The same request through another node: the node already handled it.
  request(7, 0x00F4, routeOf({0x00F4}));
  CHECK(takeStatusFrames(status, later).empty());

  // Through a relay: the reply goes back to the node that relayed the request, with the route it
  // took, and the request goes on with this node at the end of its route.
  request(8, 0x00F4, routeOf({0x00F4}));
  StatusFrame waiting[2] = {};
  CHECK(status.takeDueFrame(later, waiting[0]) && status.takeDueFrame(later, waiting[1]));
  CHECK(!status.takeDueFrame(later, frame));
  const StatusFrame &reply = waiting[0].type == MessageType::StatusReply ? waiting[0] : waiting[1];
  const StatusFrame &relayed =
      waiting[0].type == MessageType::StatusReply ? waiting[1] : waiting[0];
  CHECK(describeStatusFrame(relayed) == "request to FFFF: n 8 of 3A7F, node FFFF, route 00F4,1A2B");
  CHECK(describeStatusFrame(reply) == "reply to 00F4: n 8 of 3A7F, node 1A2B, route 00F4");
  StatusReplyMessage sent{};
  CHECK(reply.length == replyLength && decodeStatusReply(reply.body, reply.length, sent));
  CHECK(sent.state.version == 7 && sent.state.available == 9);
  CHECK(sent.state.transmitted == 12 && sent.state.neighborCount == 1);
  CHECK(sent.state.neighbors[0].id == 0x00F4 && sent.state.neighbors[0].rssi == -71);

  // Never: its own request, a request whose route already lists the node, one whose frame and
  // body disagree on who answers, and any request while the node is suspended.
  request(9, 0x00F4, routeOf({0x00F4}), false, OWN_NODE_ID);
  request(10, 0x00F4, routeOf({0x5C21, OWN_NODE_ID, 0x00F4}));
  status.handleRequest(frameHeader(MessageType::StatusRequest, 0x00F4, BROADCAST_NODE_ID, 1, 11),
                       StatusRequestMessage{11, 0x3A7F, OWN_NODE_ID, routeOf({0x00F4})}, state,
                       false, settings, now);
  request(12, 0x00F4, routeOf({0x00F4}), true);
  CHECK(takeStatusFrames(status, later).empty());
  // The suspended node did not handle the request, so it handles a later copy.
  request(12, 0x00F4, routeOf({0x00F4}));
  CHECK(takeStatusFrames(status, later).size() == 2);

  // A request whose route is full is answered and goes no further.
  request(13, 0x0008, routeOf({1, 2, 3, 4, 5, 6, 7, 8}));
  CHECK(
      takeStatusFrames(status, now + 60000) ==
      std::vector<std::string>{
          "reply to 0008: n 13 of 3A7F, node 1A2B, route 0001,0002,0003,0004,0005,0006,0007,0008"});

  // The node remembers the last STATUS_REMEMBERED_REQUESTS requests it handled.
  for (uint16_t number = 20; number < 20 + STATUS_REMEMBERED_REQUESTS; ++number) {
    request(number, 0x3A7F, routeOf({}));
    request(number, 0x3A7F, routeOf({}));
    CHECK(takeStatusFrames(status, later).size() == 2);
  }
  request(13, 0x3A7F, routeOf({}));
  CHECK(takeStatusFrames(status, later).size() == 2);

  // STATUS_PENDING_FRAMES frames wait at most; a suspension drops them all.
  for (uint16_t number = 40; number < 40 + STATUS_PENDING_FRAMES + 1; ++number) {
    request(number, 0x3A7F, routeOf({}));
  }
  CHECK(takeStatusFrames(status, later).size() == STATUS_PENDING_FRAMES);
  request(60, 0x3A7F, routeOf({}));
  status.discardFrames();
  CHECK(takeStatusFrames(status, later).empty());
  CHECK(console.output.lines.empty());
}

// A request to one node follows its route: the nodes of the route relay it and the node answers,
// all of them at once.
J5_HOST_TEST(testStatusDirectedRequest) {
  RecordingConsole console;
  NeighborTable neighbors;
  StatusService status;
  status.begin(console.events, neighbors, OWN_NODE_ID, 100);
  const RadioSettings settings = defaultRadioSettings();
  const NodeState state = nodeStateWithVersions(7, 9);
  const uint32_t now = 1000;
  const auto request = [&](uint16_t sender, uint16_t node, const StatusRoute &route,
                           bool suspended = false) {
    status.handleRequest(frameHeader(MessageType::StatusRequest, sender, OWN_NODE_ID, 1, 5),
                         StatusRequestMessage{5, 0x3A7F, node, route}, state, suspended, settings,
                         now);
  };
  const auto only = [](const char *frame) { return std::vector<std::string>{frame}; };

  // The node answers, and the reply takes the route back.
  request(0x3A7F, OWN_NODE_ID, routeOf({}));
  CHECK(takeStatusFrames(status, now) == only("reply to 3A7F: n 5 of 3A7F, node 1A2B, route -"));
  request(0x5C21, OWN_NODE_ID, routeOf({0x00F4, 0x5C21}));
  CHECK(takeStatusFrames(status, now) ==
        only("reply to 5C21: n 5 of 3A7F, node 1A2B, route 00F4,5C21"));
  // A node of the route passes the request on to the next one, or to the node after the last.
  request(0x00F4, 0x2222, routeOf({0x00F4, OWN_NODE_ID, 0x5C21}));
  CHECK(takeStatusFrames(status, now) ==
        only("request to 5C21: n 5 of 3A7F, node 2222, route 00F4,1A2B,5C21"));
  request(0x00F4, 0x2222, routeOf({0x00F4, OWN_NODE_ID}));
  CHECK(takeStatusFrames(status, now) ==
        only("request to 2222: n 5 of 3A7F, node 2222, route 00F4,1A2B"));
  // The same request again is relayed again: nothing is remembered of a directed request.
  request(0x00F4, 0x2222, routeOf({0x00F4, OWN_NODE_ID}));
  CHECK(takeStatusFrames(status, now).size() == 1);

  // A node that the request does not name does nothing, and neither does a suspended node.
  request(0x00F4, 0x2222, routeOf({0x00F4}));
  request(0x3A7F, OWN_NODE_ID, routeOf({}), true);
  request(0x00F4, 0x2222, routeOf({0x00F4, OWN_NODE_ID}), true);
  CHECK(takeStatusFrames(status, now).empty() && console.output.lines.empty());
}

// A reply travels the route of its request backwards, byte for byte, down to its requester, which
// emits status_reply.
J5_HOST_TEST(testStatusReplies) {
  RecordingConsole console;
  NeighborTable neighbors;
  StatusService status;
  status.begin(console.events, neighbors, OWN_NODE_ID, 100);
  const uint32_t now = 1000;
  StatusReplyMessage reply{5, 0x3A7F, 0x2222, routeOf({0x00F4, OWN_NODE_ID, 0x5C21}),
                           nodeStateWithVersions(7, 9)};
  reply.state.neighborCount = 1;
  reply.state.neighbors[0] = HeardNeighbor{0x5C21, -71, 9.5f};
  uint8_t body[MAXIMUM_STATUS_REPLY_SIZE];
  size_t length = 0;
  const auto receive = [&](uint16_t sender, uint16_t destination, bool suspended = false,
                           int64_t receivedAtMicros = 0) {
    length = encodeStatusReply(reply, body);
    status.handleReply(frameHeader(MessageType::StatusReply, sender, destination, 1, 9), reply,
                       body, length, receivedFrame(-80.0f, 7.0f, 0.0f, receivedAtMicros), suspended,
                       now);
  };

  receive(0x5C21, OWN_NODE_ID);
  StatusFrame relayed{};
  CHECK(status.takeDueFrame(now, relayed) && relayed.type == MessageType::StatusReply);
  CHECK(relayed.destination == 0x00F4 && relayed.length == length);
  CHECK(std::memcmp(relayed.body, body, length) == 0);
  // The first node of the route hands the reply to the requester.
  reply.route = routeOf({OWN_NODE_ID, 0x5C21});
  receive(0x5C21, OWN_NODE_ID);
  CHECK(status.takeDueFrame(now, relayed) && relayed.destination == 0x3A7F);
  // Not relayed: a reply for another node or for every node, one whose route does not list this
  // node, and any reply while the node is suspended.
  receive(0x5C21, 0x00F4);
  receive(0x5C21, BROADCAST_NODE_ID);
  receive(0x5C21, OWN_NODE_ID, true);
  reply.route = routeOf({0x00F4, 0x5C21});
  receive(0x5C21, OWN_NODE_ID);
  CHECK(!status.takeDueFrame(now, relayed) && console.output.lines.empty());

  // The requester reports the reply to a request to every node without a round trip time.
  reply.requester = OWN_NODE_ID;
  console.output.millis = 1042;
  receive(0x00F4, OWN_NODE_ID, true);
  const std::string state =
      R"("model":"V4.3","version":7,"available":9,"vm_fault":null,"vm_failing":false,"tx":12,)"
      R"("neighbors":[{"id":"5C21","rssi":-71,"snr":9.5}]})";
  CHECK(console.output.text() ==
        R"({"t":1042,"ev":"status_reply","src":"2222","n":5,"route":["00F4","5C21"],"rtt":null,)" +
            state + "\nstatus 2222 3 hops");
  CHECK(!status.takeDueFrame(now, relayed));
}

// The requests of the node itself: one to every node, which waits for nothing, and one to a node,
// which waits for its reply until a deadline that grows with the hops of its route.
J5_HOST_TEST(testStatusRequester) {
  RecordingConsole console;
  NeighborTable neighbors;
  StatusService status;
  status.begin(console.events, neighbors, OWN_NODE_ID, 100);
  const RadioSettings settings = defaultRadioSettings();
  FrameDescription description{};
  uint8_t payload[MAXIMUM_PAYLOAD_SIZE];
  StatusRequestMessage sent{};

  size_t length =
      status.buildRequest(BROADCAST_NODE_ID, routeOf({}), settings, description, payload);
  CHECK(length == STATUS_FIXED_SIZE && decodeStatusRequest(payload, length, sent));
  CHECK(sent.number == 100 && sent.requester == OWN_NODE_ID && sent.node == BROADCAST_NODE_ID);
  CHECK(description.type == MessageType::StatusRequest);
  CHECK(description.destination == BROADCAST_NODE_ID && !status.isRequestPending());
  status.onTransmitStarted(description, TransmitTiming{500, 500000, 0, 18000});
  status.poll(1000000);
  CHECK(console.output.lines.empty());

  // A request to 2222 through 00F4 and 5C21 goes to the first node of its route.
  description = FrameDescription{};
  const StatusRoute route = routeOf({0x00F4, 0x5C21});
  length = status.buildRequest(0x2222, route, settings, description, payload);
  CHECK(length == STATUS_FIXED_SIZE + 2 * STATUS_ROUTE_ENTRY_SIZE);
  CHECK(decodeStatusRequest(payload, length, sent) && sent.number == 101 && sent.node == 0x2222);
  CHECK(sent.route.length == 2 && sent.route.nodes[0] == 0x00F4 && sent.route.nodes[1] == 0x5C21);
  CHECK(description.destination == 0x00F4 && status.isRequestPending());
  // A request that waits in the queue does not expire, however long it waits.
  status.poll(1000000);
  CHECK(console.output.lines.empty() && status.isRequestPending());

  // Three hops: for each, the request, the largest reply for the route and the margin.
  const uint32_t requestTimeOnAir = computeTimeOnAirMicros(FRAME_OVERHEAD + length, settings);
  const uint32_t replyTimeOnAir =
      computeTimeOnAirMicros(FRAME_OVERHEAD + length + MAXIMUM_NODE_STATE_SIZE, settings);
  const uint32_t deadline = 3 * (roundUpToMillis(requestTimeOnAir) +
                                 roundUpToMillis(replyTimeOnAir) + RESPONSE_MARGIN_MS);
  status.onTransmitStarted(description, TransmitTiming{1002, 5000000, 0, requestTimeOnAir});
  StatusReplyMessage reply{101, OWN_NODE_ID, 0x2222, route, nodeStateWithVersions(7, 9)};
  uint8_t body[MAXIMUM_STATUS_REPLY_SIZE];
  const auto receive = [&](int64_t receivedAtMicros) {
    const size_t replyLength = encodeStatusReply(reply, body);
    status.handleReply(frameHeader(MessageType::StatusReply, 0x00F4, OWN_NODE_ID, 1, 9), reply,
                       body, replyLength, receivedFrame(-80.0f, 7.0f, 0.0f, receivedAtMicros),
                       false, 1100);
  };
  const std::string state =
      R"("model":"V4.3","version":7,"available":9,"vm_fault":null,"vm_failing":false,"tx":12,)"
      R"("neighbors":[]})";
  // The reply to an earlier request, or of another node, is reported and leaves the request
  // waiting.
  console.output.millis = 1100;
  reply.number = 100;
  receive(5090000);
  CHECK(console.output.text() ==
        R"({"t":1100,"ev":"status_reply","src":"2222","n":100,"route":["00F4","5C21"],)"
        R"("rtt":null,)" +
            state + "\nstatus 2222 3 hops");
  CHECK(status.isRequestPending());
  console.clear();
  reply.number = 101;
  receive(5090500);
  CHECK(console.output.text() ==
        R"({"t":1100,"ev":"status_reply","src":"2222","n":101,"route":["00F4","5C21"],)"
        R"("rtt":90500,)" +
            state + "\nstatus 2222 3 hops");
  CHECK(!status.isRequestPending());
  status.poll(1002 + deadline);
  CHECK(console.output.lines.size() == 2);

  // A lost reply, with a deadline past the wrap of millis(). A neighbor is one hop away.
  console.clear();
  description = FrameDescription{};
  length = status.buildRequest(0x3A7F, routeOf({}), settings, description, payload);
  CHECK(description.destination == 0x3A7F);
  const uint32_t neighborDeadline =
      roundUpToMillis(computeTimeOnAirMicros(FRAME_OVERHEAD + length, settings)) +
      roundUpToMillis(
          computeTimeOnAirMicros(FRAME_OVERHEAD + length + MAXIMUM_NODE_STATE_SIZE, settings)) +
      RESPONSE_MARGIN_MS;
  const uint32_t beforeWrap = 0xFFFFFF00u;
  const uint32_t lostMillis = beforeWrap + neighborDeadline;
  CHECK(lostMillis < beforeWrap);
  status.onTransmitStarted(
      description,
      TransmitTiming{beforeWrap, 0, 0, computeTimeOnAirMicros(FRAME_OVERHEAD + length, settings)});
  status.poll(0xFFFFFFFFu);
  status.poll(lostMillis - 1);
  CHECK(console.output.lines.empty());
  console.output.millis = lostMillis;
  status.poll(lostMillis);
  CHECK(console.output.text() == R"({"t":)" + std::to_string(lostMillis) +
                                     R"(,"ev":"status_lost","dst":"3A7F","n":102,"hops":1,)"
                                     R"("timeout":)" +
                                     std::to_string(neighborDeadline) + "}\nstatus 3A7F lost");
  CHECK(!status.isRequestPending());

  // A request that does not go out leaves no request pending.
  status.buildRequest(0x3A7F, routeOf({}), settings, description, payload);
  status.onTransmitFailed(description);
  CHECK(!status.isRequestPending());
}

// ---------------------------------------------------------------------------------------------
// Test runs

// Records when the node is left without runs.
class RecordingTestRunListener : public TestRunListener {
public:
  std::vector<uint32_t> ends;

  void onRunsEnded(uint32_t nowMillis) override { ends.push_back(nowMillis); }
};

J5_HOST_TEST(testTestRunSender) {
  RecordingConsole console;
  RecordingTestRunListener listener;
  TestRunService runs;
  runs.begin(console.events, listener);
  FrameDescription description{};
  uint8_t payload[MAXIMUM_PAYLOAD_SIZE];

  console.output.millis = 1000;
  runs.startSending(2, 8, 0, 1000);
  CHECK(console.output.text() == R"({"t":1000,"ev":"run_start","run":1,"count":2,"size":8,)"
                                 R"("interval":0})"
                                 "\nrun 1 start 2x8");
  CHECK(runs.isActive() && runs.isSending() && runs.isFrameDue(1000));
  CHECK(runs.buildNextFrame(description, payload) == 8);
  CHECK(description.type == MessageType::Test && description.destination == BROADCAST_NODE_ID);
  CHECK(description.run == 1 && description.index == 0);
  TestMessage sent{};
  CHECK(decodeTest(payload, 8, sent) && sent.run == 1 && sent.index == 0 && sent.count == 2);
  runs.onTransmitStarted(description, TransmitTiming{1000, 10, 0, 0});
  CHECK(!runs.isFrameDue(1000));
  runs.onTransmitDone(description, TransmitTiming{1001, 10, 20, 0});
  CHECK(runs.isFrameDue(1001));
  runs.buildNextFrame(description, payload);
  CHECK(description.index == 1);
  runs.onTransmitStarted(description, TransmitTiming{1002, 30, 0, 0});
  console.clear();
  console.output.millis = 1003;
  // The run ends with its last frame, from the start of the first frame to the end of the last.
  runs.onTransmitDone(description, TransmitTiming{1003, 30, 40, 0});
  CHECK(console.output.text() == R"({"t":1003,"ev":"run_done","run":1,"count":2,"sent":2,)"
                                 R"("duration":30,"aborted":false})"
                                 "\nrun 1 done 2/2");
  CHECK(!runs.isActive() && listener.ends == std::vector<uint32_t>{1003});

  // A stop waits for the frame on the air.
  runs.startSending(5, 8, 100, 2000);
  runs.buildNextFrame(description, payload);
  runs.onTransmitStarted(description, TransmitTiming{2000, 50, 0, 0});
  runs.requestStop();
  console.clear();
  runs.poll(2000);
  CHECK(console.output.lines.empty() && runs.isSending());
  console.output.millis = 2001;
  runs.onTransmitDone(description, TransmitTiming{2001, 50, 60, 0});
  CHECK(console.output.text() == R"({"t":2001,"ev":"run_done","run":2,"count":5,"sent":1,)"
                                 R"("duration":10,"aborted":true})"
                                 "\nrun 2 done 1/5");

  // A frame that does not go out ends the run at the next pass; the console reports it as
  // aborted, as a stop.
  runs.startSending(5, 8, 0, 3000);
  runs.buildNextFrame(description, payload);
  console.clear();
  runs.onTransmitFailed(description);
  CHECK(console.output.lines.empty() && !runs.isFrameDue(3000));
  console.output.millis = 3000;
  runs.poll(3000);
  CHECK(console.output.text() == R"({"t":3000,"ev":"run_done","run":3,"count":5,"sent":0,)"
                                 R"("duration":0,"aborted":true})"
                                 "\nrun 3 done 0/5");
  // A stop with no frame on the air ends the run at the next pass.
  runs.startSending(5, 8, 0, 4000);
  runs.requestStop();
  CHECK(!runs.isFrameDue(4000));
  runs.poll(4000);
  CHECK(!runs.isActive());
  CHECK(listener.ends == (std::vector<uint32_t>{1003, 2001, 3000, 4000}));
}

J5_HOST_TEST(testTestRunReceiver) {
  RecordingConsole console;
  RecordingTestRunListener listener;
  TestRunService runs;
  runs.begin(console.events, listener);
  const RadioSettings settings = defaultRadioSettings();
  const FrameHeader header = frameHeader(MessageType::Test, 0x3A7F, BROADCAST_NODE_ID, 1, 30);

  console.output.millis = 5000;
  runs.handleTestFrame(header, TestMessage{9, 0, 2, 100, 8}, receivedFrame(-50.0f, 8.0f, -12.4f),
                       settings, 5000);
  CHECK(console.output.text() == R"({"t":5000,"ev":"test_rx","src":"3A7F","run":9,"index":0,)"
                                 R"("count":2,"size":8,"rssi":-50,"snr":8,"ferr":-12})"
                                 "\nrun 9 from 3A7F");
  CHECK(runs.isActive() && !runs.isSending());
  console.clear();
  console.output.millis = 5100;
  runs.handleTestFrame(header, TestMessage{9, 1, 2, 100, 8}, receivedFrame(-60.0f, 6.0f, 3.0f),
                       settings, 5100);
  CHECK(console.output.text() ==
        R"({"t":5100,"ev":"test_rx","src":"3A7F","run":9,"index":1,"count":2,"size":8,)"
        R"("rssi":-60,"snr":6,"ferr":3})"
        "\n"
        R"({"t":5100,"ev":"run_end","src":"3A7F","run":9,"count":2,"received":2,"pdr":1,)"
        R"("rssi_avg":-55,"rssi_min":-60,"rssi_max":-50,"snr_avg":7,"first":5000,"last":5100,)"
        R"("reason":"complete"})"
        "\nrun 9 end 2/2");
  CHECK(!runs.isActive() && listener.ends == std::vector<uint32_t>{5100});

  // Without another frame for runReceptionDeadlineMillis(), from the interval and the time on air
  // of the frame, the run is over.
  const ReceivedFrame lonely = receivedFrame(-51.25f, 7.5f);
  runs.handleTestFrame(header, TestMessage{10, 0, 3, 100, 8}, lonely, settings, 6000);
  const uint32_t endMillis =
      6000 + runReceptionDeadlineMillis(100, computeTimeOnAirMicros(lonely.length, settings));
  console.clear();
  runs.poll(endMillis - 1);
  CHECK(console.output.lines.empty() && runs.isActive());
  console.output.millis = endMillis;
  runs.poll(endMillis);
  CHECK(console.output.text() ==
        R"({"t":)" + std::to_string(endMillis) +
            R"(,"ev":"run_end","src":"3A7F","run":10,"count":3,"received":1,"pdr":0.3333,)"
            R"("rssi_avg":-51.3,"rssi_min":-51.3,"rssi_max":-51.3,"snr_avg":7.5,"first":6000,)"
            R"("last":6000,"reason":"timeout"})"
            "\nrun 10 end 1/3");
  CHECK(listener.ends.size() == 2);

  // A new run from the same source ends the previous one first.
  console.output.millis = 9000;
  runs.handleTestFrame(header, TestMessage{11, 0, 5, 0, 8}, receivedFrame(-50.0f, 8.0f), settings,
                       9000);
  console.clear();
  console.output.millis = 9100;
  runs.handleTestFrame(header, TestMessage{12, 0, 5, 0, 8}, receivedFrame(-50.0f, 8.0f), settings,
                       9100);
  CHECK(console.output.lines.size() == 4);
  CHECK(console.output.lines[0].find(R"("ev":"run_end","src":"3A7F","run":11,)") !=
        std::string::npos);
  CHECK(console.output.lines[0].find(R"("reason":"timeout")") != std::string::npos);
  CHECK(console.output.lines[2].find(R"("ev":"test_rx","src":"3A7F","run":12,)") !=
        std::string::npos);
  CHECK(console.output.lines[3] == "run 12 from 3A7F");
  // The node never stopped receiving, so the listener heard no end.
  CHECK(listener.ends.size() == 2 && runs.isActive());

  // Without a free slot the frame is reported but no run opens.
  for (uint16_t source = 1; source < MAXIMUM_RECEIVER_RUNS; ++source) {
    runs.handleTestFrame(frameHeader(MessageType::Test, source, BROADCAST_NODE_ID, 1, 1),
                         TestMessage{1, 0, 5, 0, 8}, receivedFrame(-50.0f, 8.0f), settings, 9200);
  }
  console.clear();
  runs.handleTestFrame(
      frameHeader(MessageType::Test, MAXIMUM_RECEIVER_RUNS, BROADCAST_NODE_ID, 1, 1),
      TestMessage{1, 0, 5, 0, 8}, receivedFrame(-50.0f, 8.0f), settings, 9300);
  CHECK(console.output.lines.size() == 1);
}

// ---------------------------------------------------------------------------------------------
// Activation

// Makes an image of the program, signed with the development key, the available version of the
// node, as load_image does.
static void makeAvailable(NodeServices &services, uint32_t version, const char *program) {
  char detail[ERROR_DETAIL_CAPACITY];
  CHECK(services.transfer.loadImage(buildSignedImage(version, program).c_str(), detail,
                                    sizeof(detail)) == ImageLoad::Accepted);
}

J5_HOST_TEST(testActivationRule) {
  SimulatedNode node(OWN_NODE_ID);
  RecordingConsole &console = node.console;
  NodeServices &services = node.services;
  ActivationController &activation = services.activation;
  // PRINT R1; HALT.
  const char *const print = "010100";

  // Only an available version newer than the active one activates: none is available yet.
  CHECK(!activation.activateAvailable(ActivationCause::Hello, 0x3A7F, 500));
  CHECK(console.output.lines.empty() && activation.activeVersion() == 0);
  makeAvailable(services, 5, print);
  // The HELLO that announces the available version leaves before the activation.
  FrameDescription description{};
  uint8_t payload[MAXIMUM_PAYLOAD_SIZE];
  services.presence.buildHello(services.announcedState(), 1000, description, payload);
  console.clear();
  CHECK(!services.presence.isImmediateRequested());
  console.output.millis = 1000;
  CHECK(activation.activateAvailable(ActivationCause::Hello, 0x3A7F, 1000));
  CHECK(console.output.text() ==
        R"({"t":1000,"ev":"activation","version":5,"previous":0,"cause":"hello","src":"3A7F"})"
        "\n"
        R"({"t":1000,"ev":"vm","version":5,"size":3,"starts":0,"registers":[0,0,0,0]})"
        "\nVM: program v5");
  // The HELLO announces the new active version at once.
  CHECK(activation.activeVersion() == 5 && services.presence.isImmediateRequested());
  console.clear();
  CHECK(!activation.activateAvailable(ActivationCause::Neighbor, 0x3A7F, 1000));
  CHECK(console.output.lines.empty() && activation.activeVersion() == 5);

  // The program starts at once. After a PRINT the VM waits VM_MINIMUM_PRINT_INTERVAL_MS; after
  // HALT it starts again from address 0 once VM_RESTART_DELAY_MS have passed.
  activation.poll(1000);
  CHECK(console.output.text() == R"({"t":1000,"ev":"vm_print","n":1,"reg":1,"value":0})"
                                 "\nVM: R1 - 0x00000000");
  console.clear();
  activation.poll(1000);
  activation.poll(1000 + VM_MINIMUM_PRINT_INTERVAL_MS - 1);
  CHECK(console.output.lines.empty());
  const uint32_t halted = 1000 + VM_MINIMUM_PRINT_INTERVAL_MS;
  activation.poll(halted);
  CHECK(console.output.text() == "VM: HALT stop-reset");
  console.clear();
  activation.poll(halted + VM_RESTART_DELAY_MS - 1);
  CHECK(console.output.lines.empty());
  const int32_t registers[REGISTER_COUNT] = {-1, -2, 3, 2147483647};
  console.output.millis = 2000;
  activation.loadRegisters(registers);
  CHECK(console.output.text() ==
        R"({"t":2000,"ev":"vm","version":5,"size":3,"starts":1,"registers":[-1,-2,3,2147483647]})"
        "\nVM: registers loaded");
  console.clear();
  console.output.millis = 11100;
  activation.poll(halted + VM_RESTART_DELAY_MS);
  CHECK(console.output.text() == R"({"t":11100,"ev":"vm_print","n":2,"reg":1,"value":-1})"
                                 "\nVM: R1 - 0xFFFFFFFF");

  // A console activation has no source, and starts the program at once even during the wait
  // that follows a PRINT. DIVI R1, 0; HALT: every start faults.
  makeAvailable(services, 6, "16010000000000");
  console.clear();
  console.output.millis = 20000;
  CHECK(activation.activateAvailable(ActivationCause::Console, NO_NODE_ID, 20000));
  activation.poll(20000);
  CHECK(console.output.text() ==
        R"({"t":20000,"ev":"activation","version":6,"previous":5,"cause":"console","src":null})"
        "\n"
        R"({"t":20000,"ev":"vm","version":6,"size":7,"starts":0,"registers":[-1,-2,3,2147483647]})"
        "\nVM: program v6\n"
        R"({"t":20000,"ev":"vm_fault","starts":1,"pc":0,"reason":"division_by_zero"})"
        "\nVM: division_by_zero");
  CHECK(activation.lastFault() == VmFault::DivisionByZero && activation.hasFaultedSinceReport());

  // A neighbor activation names the neighbor; the load clears the faults.
  makeAvailable(services, 7, print);
  console.clear();
  console.output.millis = 30000;
  CHECK(activation.activateAvailable(ActivationCause::Neighbor, 0x00F4, 30000));
  CHECK(
      console.output.lines[0] ==
      R"({"t":30000,"ev":"activation","version":7,"previous":6,"cause":"neighbor","src":"00F4"})");
  CHECK(activation.lastFault() == VmFault::None && !activation.hasFaultedSinceReport());
  console.clear();
  activation.reportProgram();
  CHECK(console.output.text() == R"({"t":30000,"ev":"program","version":7,"size":3,)"
                                 R"("code":"010100"})");

  // SLEEP 50; PRINT R1; HALT: the VM runs nothing until the wait of SLEEP has passed.
  makeAvailable(services, 8,
                "03320000000101"
                "00");
  CHECK(activation.activateAvailable(ActivationCause::Console, NO_NODE_ID, 40000));
  console.clear();
  activation.poll(40000);
  activation.poll(40049);
  CHECK(console.output.lines.empty());
  console.output.millis = 40050;
  activation.poll(40050);
  CHECK(console.output.text() == R"({"t":40050,"ev":"vm_print","n":1,"reg":1,"value":-1})"
                                 "\nVM: R1 - 0xFFFFFFFF");

  // LOAD R2, 7; PINM R1, R2; HALT: the VM has pins 0 to 2 only, so a program that names a GPIO,
  // here the one that powers the front end of the V4.3, stops with invalid_pin before it touches
  // any pin.
  makeAvailable(services, 9,
                "020207000000"
                "400102"
                "00");
  CHECK(activation.activateAvailable(ActivationCause::Console, NO_NODE_ID, 50000));
  console.clear();
  console.output.millis = 50000;
  activation.poll(50000);
  CHECK(console.output.text() ==
        R"({"t":50000,"ev":"vm_fault","starts":1,"pc":6,"reason":"invalid_pin"})"
        "\nVM: invalid_pin");
  CHECK(!node.pins.configured[7]);
}

// The chain that runs across the services, connected as on the node: an image loaded by the
// console is announced at once; a neighbor that runs it activates it through its HELLO, after the
// hello event, and the new active version is announced at once too.
J5_HOST_TEST(testActivationThroughNeighborHello) {
  SimulatedNode node(OWN_NODE_ID);
  RecordingConsole &console = node.console;
  NodeServices &services = node.services;
  FrameDescription description{};
  uint8_t payload[MAXIMUM_PAYLOAD_SIZE];
  const AnnouncedState own{};

  char detail[ERROR_DETAIL_CAPACITY];
  CHECK(services.transfer.loadImage(SIGNED_IMAGE_VECTOR_IMAGE, detail, sizeof(detail)) ==
        ImageLoad::Accepted);
  CHECK(services.isHelloDue(100));
  services.presence.buildHello(own, 100, description, payload);
  CHECK(!services.isHelloDue(100));

  const HelloMessage hello{
      AnnouncedState{SIGNED_IMAGE_VECTOR_VERSION, SIGNED_IMAGE_VECTOR_VERSION}};
  console.clear();
  console.output.millis = 200;
  services.presence.handleHello(frameHeader(MessageType::Hello, 0x3A7F, BROADCAST_NODE_ID, 1, 1),
                                hello, receivedFrame(-60.0f, 8.0f), 200);
  CHECK(console.output.lines.size() == 5);
  CHECK(console.output.lines[0].find(R"("ev":"hello","src":"3A7F")") != std::string::npos);
  const std::string version = std::to_string(SIGNED_IMAGE_VECTOR_VERSION);
  CHECK(console.output.lines[2] == R"({"t":200,"ev":"activation","version":)" + version +
                                       R"(,"previous":0,"cause":"hello","src":"3A7F"})");
  CHECK(services.activation.activeVersion() == SIGNED_IMAGE_VECTOR_VERSION);
  CHECK(services.isHelloDue(200));

  // The same HELLO again changes nothing: the version is already active.
  services.presence.buildHello(own, 200, description, payload);
  console.clear();
  console.output.millis = 300;
  services.presence.handleHello(frameHeader(MessageType::Hello, 0x3A7F, BROADCAST_NODE_ID, 1, 2),
                                hello, receivedFrame(-60.0f, 8.0f), 300);
  CHECK(console.output.lines.size() == 2 && !services.isHelloDue(300));
}
