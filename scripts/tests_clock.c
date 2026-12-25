// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The clock of the app's tests on another day (scripts/tests_day.sh).
//
// DateTime.now() asks gettimeofday, so a process that loads this library first
// lives TESTS_CLOCK_AHEAD seconds from now. No other clock moves: whatever
// waits or measures reads another one. libfaketime moves those too, and with it
// the test processes waited until the job ran into its time limit.
#include <stdlib.h>
#include <sys/time.h>
#include <time.h>

static long long ahead;

// Reads the distance once, before the program has a second thread.
__attribute__((constructor)) static void read_distance(void) {
  const char *seconds = getenv("TESTS_CLOCK_AHEAD");
  if (seconds != NULL) ahead = atoll(seconds);
}

// Answers what the C library answers, that many seconds later.
int gettimeofday(struct timeval *restrict now, void *restrict zone) {
  struct timespec real;
  (void)zone;
  if (clock_gettime(CLOCK_REALTIME, &real) != 0) return -1;
  now->tv_sec = real.tv_sec + ahead;
  now->tv_usec = real.tv_nsec / 1000;
  return 0;
}
