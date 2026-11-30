#include "hello_message.h"

#include "../encoding/byte_order.h"

namespace firmware {

size_t encodeHello(const HelloMessage &message, uint8_t *output) {
  writeUint32(output + HELLO_VERSION_OFFSET, message.announced.version);
  writeUint32(output + HELLO_AVAILABLE_OFFSET, message.announced.available);
  return HELLO_SIZE;
}

bool decodeHello(const uint8_t *payload, size_t length, HelloMessage &message) {
  if (length != HELLO_SIZE) {
    return false;
  }
  message.announced.version = readUint32(payload + HELLO_VERSION_OFFSET);
  message.announced.available = readUint32(payload + HELLO_AVAILABLE_OFFSET);
  return true;
}

} // namespace firmware
