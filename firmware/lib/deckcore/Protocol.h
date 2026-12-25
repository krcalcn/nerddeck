#pragma once

#include <cstdint>
#include <string>
#include <vector>

#include "Layout.h"

constexpr int kLargestIcon = 40;

// Colors as 0xRRGGBB.
struct Theme {
  uint32_t background = 0x000000, top = 0x161616, text = 0xFFFFFF, soft = 0xD1D1D1, dim = 0x878787, line = 0x2C2C2C;
  uint32_t link = 0x85B7EB, soon = 0xFAC775, now = 0xF09595, playing = 0x97C459, paused = 0xB3B3B3;
};

struct Icon {
  int size = 0;
  std::vector<uint8_t> pixels;
};

enum class Status { None, Running, Done, Failed, On, Confirm };

struct Clock {
  std::string time, date;
  bool muted = false;
};

enum class ClaudeKind { None, Needs, Done, Working };

enum class MeetKind { Normal, Soon, Now, Dim };

struct Meeting {
  std::string title, when;
  MeetKind kind = MeetKind::Dim;
  bool join = false;
};

struct Song {
  std::string text;
  bool playing = false;
};

struct Button {
  std::string label;
  uint32_t color = 0, ink = 0, border = 0;
  Status status = Status::None;
  bool holds = false;
};

struct Screen {
  int rev = 0;
  Layout layout = {};
  Theme theme;
  Clock clock;
  ClaudeKind claude = ClaudeKind::None;
  Meeting meeting;
  Song song;
  std::vector<Button> buttons;
};

enum class MsgType { Invalid, Screen, Part, Icon, Ping, Ack };

enum class Part { Clock, Claude, Meeting, Song, Button };

struct HostMsg {
  MsgType type = MsgType::Invalid;
  int rev = 0;
  int index = 0;
  int n = 0;
  int count = 0;
  // A part message fills in only its own part of the screen, or the button.
  Part part = Part::Clock;
  Screen screen;
  Button button;
  Icon icon;
};

// The JSON, a tab, and its CRC-32. The newline is added when sending.
std::string sealed(const std::string& json);

// Returns MsgType::Invalid for noise, damaged lines, and unknown messages.
HostMsg parseHost(const std::string& line);

std::string helloLine();
std::string pressLine(int n, int at, bool hold, int rev);
