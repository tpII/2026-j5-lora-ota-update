#include "duplicate_filter.h"

#include "least_recently_heard.h"

namespace firmware {

bool DuplicateFilter::acceptIfNew(uint16_t source, uint8_t epoch, uint16_t sequence,
                                  uint32_t nowMillis) {
  Entry *entry = findEntry(source);
  if (entry == nullptr) {
    entry = allocateEntry();
    entry->used = true;
    entry->source = source;
  } else if (nowMillis - entry->lastHeardMillis < TRACKED_SOURCE_EXPIRY_MS) {
    // A later epoch means the source rebooted or its sequence wrapped around; within one epoch,
    // only a later sequence is new.
    const int8_t epochDistance = static_cast<int8_t>(static_cast<uint8_t>(epoch - entry->epoch));
    const int16_t sequenceDistance =
        static_cast<int16_t>(static_cast<uint16_t>(sequence - entry->sequence));
    if (epochDistance < 0 || (epochDistance == 0 && sequenceDistance <= 0)) {
      return false;
    }
  }
  entry->epoch = epoch;
  entry->sequence = sequence;
  entry->lastHeardMillis = nowMillis;
  return true;
}

DuplicateFilter::Entry *DuplicateFilter::findEntry(uint16_t source) {
  for (Entry &entry : entries_) {
    if (entry.used && entry.source == source) {
      return &entry;
    }
  }
  return nullptr;
}

DuplicateFilter::Entry *DuplicateFilter::allocateEntry() {
  for (Entry &entry : entries_) {
    if (!entry.used) {
      return &entry;
    }
  }
  return leastRecentlyHeard(entries_, MAXIMUM_TRACKED_SOURCES);
}

} // namespace firmware
