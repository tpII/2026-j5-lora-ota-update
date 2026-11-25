#ifndef J5_DUPLICATE_FILTER_H
#define J5_DUPLICATE_FILTER_H

#include <stddef.h>
#include <stdint.h>

#include "../protocol/protocol_contract.h"

namespace firmware {

// Remembers, per source, the epoch and sequence of the last accepted frame
// (docs/adrs/0005-frame-without-hop-count.md). Epochs compare in arithmetic modulo 2^8 and
// sequences in arithmetic modulo 2^16, so a copy of an older frame that a relay brings late is a
// repetition. A source of which no frame is accepted for TRACKED_SOURCE_EXPIRY_MS is forgotten:
// a node that lost its stored epoch starts again from a low one and is heard after that time.
class DuplicateFilter {
public:
  // Returns true and records the frame when it is newer than the last one accepted from its
  // source, or when the source is forgotten; returns false for a repeated or older frame.
  bool acceptIfNew(uint16_t source, uint8_t epoch, uint16_t sequence, uint32_t nowMillis);

private:
  struct Entry {
    uint16_t source;
    uint8_t epoch;
    uint16_t sequence;
    uint32_t lastHeardMillis;
    bool used;
  };

  Entry *findEntry(uint16_t source);
  Entry *allocateEntry();

  Entry entries_[MAXIMUM_TRACKED_SOURCES] = {};
};

} // namespace firmware

#endif
