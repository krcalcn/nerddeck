#include "PressQueue.h"

#include "Protocol.h"

namespace {
constexpr size_t kMostWaiting = 4;
constexpr uint32_t kResendMs = 250;
constexpr uint32_t kGiveUpMs = 2000;
}

void PressQueue::add(int target, bool hold, int rev, uint32_t nowMs) {
  if (waiting_.size() >= kMostWaiting) return;
  waiting_.push_back({next_++, target, hold, rev, nowMs, 0, false});
}

std::string PressQueue::due(uint32_t nowMs) {
  while (!waiting_.empty() && nowMs - waiting_.front().tappedAt >= kGiveUpMs) waiting_.pop_front();
  if (waiting_.empty()) return "";
  Press& press = waiting_.front();
  if (press.sent && nowMs - press.sentAt < kResendMs) return "";
  press.sent = true;
  press.sentAt = nowMs;
  return pressLine(press.n, press.target, press.hold, press.rev);
}

void PressQueue::ack(int n) {
  if (!waiting_.empty() && waiting_.front().n == n) waiting_.pop_front();
}
