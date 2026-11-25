// Host tests of the duplicate filter.

#include "host_test_harness.h"
#include "network/duplicate_filter.h"

using namespace firmware;

J5_HOST_TEST(testDuplicateFilter) {
  DuplicateFilter filter;
  CHECK(filter.acceptIfNew(0x3A7F, 5, 10, 0));
  CHECK(!filter.acceptIfNew(0x3A7F, 5, 10, 1));
  CHECK(filter.acceptIfNew(0x3A7F, 5, 11, 2));
  CHECK(!filter.acceptIfNew(0x3A7F, 5, 9, 3));

  bool everyStepAccepted = true;
  for (uint32_t sequence = 12; sequence <= 0xFFFF; ++sequence) {
    everyStepAccepted &= filter.acceptIfNew(0x3A7F, 5, static_cast<uint16_t>(sequence), 4);
  }
  CHECK(everyStepAccepted);
  // One step past 0xFFFF is later in arithmetic modulo 2^16; a jump back is a repetition.
  CHECK(filter.acceptIfNew(0x3A7F, 5, 0x0000, 5));
  CHECK(!filter.acceptIfNew(0x3A7F, 5, 0xFFF0, 5));
  // A later epoch is new whatever its sequence; a copy of a frame of the earlier epoch, which a
  // relay brings late, is a repetition.
  CHECK(filter.acceptIfNew(0x3A7F, 6, 0, 6));
  CHECK(!filter.acceptIfNew(0x3A7F, 6, 0, 7));
  CHECK(!filter.acceptIfNew(0x3A7F, 5, 0x0001, 7));

  // A full table replaces the source heard least recently, wherever its entry is: 0x3A7F, the
  // first one in, was heard again after the others.
  for (uint16_t source = 1; source < MAXIMUM_TRACKED_SOURCES; ++source) {
    CHECK(filter.acceptIfNew(source, 1, 1, 100 + source));
  }
  CHECK(filter.acceptIfNew(0x3A7F, 6, 1, 150));
  CHECK(filter.acceptIfNew(MAXIMUM_TRACKED_SOURCES, 1, 1, 160));
  CHECK(!filter.acceptIfNew(0x3A7F, 6, 1, 170) && !filter.acceptIfNew(2, 1, 1, 170));
  CHECK(filter.acceptIfNew(1, 1, 1, 180));
}

// Epochs compare in arithmetic modulo 2^8, and a source of which nothing is accepted for
// TRACKED_SOURCE_EXPIRY_MS is forgotten, so a node that lost its stored epoch is heard again.
J5_HOST_TEST(testDuplicateFilterEpochs) {
  DuplicateFilter filter;
  CHECK(filter.acceptIfNew(0x3A7F, 255, 40, 0));
  CHECK(filter.acceptIfNew(0x3A7F, 0, 0, 10));
  CHECK(!filter.acceptIfNew(0x3A7F, 255, 41, 20));

  // A node that lost its stored epoch can come back with one that looks earlier: it is ignored
  // until the expiry, which its refused frames do not renew.
  CHECK(!filter.acceptIfNew(0x3A7F, 200, 0, 30));
  CHECK(!filter.acceptIfNew(0x3A7F, 200, 1, 10 + TRACKED_SOURCE_EXPIRY_MS - 1));
  CHECK(filter.acceptIfNew(0x3A7F, 200, 2, 10 + TRACKED_SOURCE_EXPIRY_MS));
  CHECK(!filter.acceptIfNew(0x3A7F, 200, 2, 10 + TRACKED_SOURCE_EXPIRY_MS));
}
