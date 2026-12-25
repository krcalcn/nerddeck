#pragma once

#include <cstdint>
#include <deque>
#include <string>

// Holds taps until the Mac acknowledges them.
class PressQueue {
 public:
  void add(int target, bool hold, int rev, uint32_t nowMs);
  std::string due(uint32_t nowMs);
  void ack(int n);

 private:
  struct Press {
    int n;
    int target;
    bool hold;
    int rev;
    uint32_t tappedAt;
    uint32_t sentAt;
    bool sent;
  };
  std::deque<Press> waiting_;
  int next_ = 1;
};
