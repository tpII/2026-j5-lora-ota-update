#ifndef J5_HELLO_MESSAGE_H
#define J5_HELLO_MESSAGE_H

#include <stddef.h>
#include <stdint.h>

#include "../protocol/protocol_contract.h"

namespace firmware {

// What a node announces in its HELLO: the versions with which its neighbors decide to send it an
// image and to activate one. The rest of its state travels in a STATUS_REPLY (status_message.h).
struct AnnouncedState {
  uint32_t version;   // active version
  uint32_t available; // available version
};

// Body of a HELLO (docs/protocol/frame.md). Its size and offsets are in the protocol contract.
struct HelloMessage {
  AnnouncedState announced;
};

// Returns the body length, HELLO_SIZE.
size_t encodeHello(const HelloMessage &message, uint8_t *output);
// False when the body is not HELLO_SIZE bytes long.
bool decodeHello(const uint8_t *payload, size_t length, HelloMessage &message);

} // namespace firmware

#endif
