#pragma once

#include <array>

constexpr int kScreenWidth = 320;
constexpr int kScreenHeight = 240;

// Places on the screen. Buttons are 0-3.
constexpr int kButtonCount = 4;
constexpr int kMeeting = 4;
constexpr int kClaude = 5;
constexpr int kClock = 6;
constexpr int kSong = 7;
constexpr int kPlaceCount = 8;

struct Box {
  int x, y, w, h;
};

// Where each place is. A place with no width is not shown.
using Layout = std::array<Box, kPlaceCount>;

// Returns 0-3 for buttons, kMeeting, kClaude, or -1 for anything that cannot be tapped.
int targetAt(const Layout& layout, int x, int y);
