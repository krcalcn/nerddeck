#include "Protocol.h"

#include <ArduinoJson.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <utility>

namespace {

std::string checksum(const char* data, size_t size) {
  uint32_t crc = 0xFFFFFFFF;
  for (size_t i = 0; i < size; i++) {
    crc ^= static_cast<uint8_t>(data[i]);
    for (int bit = 0; bit < 8; bit++) crc = (crc >> 1) ^ (crc & 1 ? 0xEDB88320 : 0);
  }
  char text[9];
  snprintf(text, sizeof(text), "%08lx", static_cast<unsigned long>(crc ^ 0xFFFFFFFF));
  return text;
}

int base64Value(char c) {
  if (c >= 'A' && c <= 'Z') return c - 'A';
  if (c >= 'a' && c <= 'z') return c - 'a' + 26;
  if (c >= '0' && c <= '9') return c - '0' + 52;
  if (c == '+') return 62;
  if (c == '/') return 63;
  return -1;
}

bool decodeBase64(const char* text, std::vector<uint8_t>& out) {
  uint32_t bits = 0;
  int have = 0;
  for (; *text && *text != '='; text++) {
    int value = base64Value(*text);
    if (value < 0) return false;
    bits = (bits << 6) | value;
    have += 6;
    if (have >= 8) {
      have -= 8;
      out.push_back((bits >> have) & 0xFF);
    }
  }
  return true;
}

template <typename T, size_t N>
bool readName(const char* text, const std::pair<const char*, T> (&names)[N], T& out) {
  if (!text) return false;
  for (const auto& entry : names) {
    if (strcmp(text, entry.first) == 0) {
      out = entry.second;
      return true;
    }
  }
  return false;
}

constexpr std::pair<const char*, Status> kStatuses[] = {
    {"none", Status::None}, {"running", Status::Running}, {"done", Status::Done},
    {"failed", Status::Failed}, {"on", Status::On}, {"confirm", Status::Confirm}};
constexpr std::pair<const char*, ClaudeKind> kClaudeKinds[] = {
    {"none", ClaudeKind::None}, {"needs", ClaudeKind::Needs}, {"done", ClaudeKind::Done}, {"working", ClaudeKind::Working}};
constexpr std::pair<const char*, MeetKind> kMeetKinds[] = {
    {"normal", MeetKind::Normal}, {"soon", MeetKind::Soon}, {"now", MeetKind::Now}, {"dim", MeetKind::Dim}};
constexpr std::pair<const char*, Part> kParts[] = {
    {"clock", Part::Clock}, {"claude", Part::Claude}, {"meet", Part::Meeting}, {"song", Part::Song}, {"button", Part::Button}};

bool readText(JsonVariantConst json, std::string& out) {
  const char* text = json;
  if (!text) return false;
  out = text;
  return true;
}

bool readColor(JsonVariantConst json, uint32_t& out) {
  const char* color = json;
  if (!color || strlen(color) != 6) return false;
  char* end;
  out = strtoul(color, &end, 16);
  return !*end;
}

bool readLayout(JsonArrayConst json, Layout& out) {
  if (json.size() != out.size()) return false;
  for (size_t i = 0; i < out.size(); i++) {
    JsonArrayConst sides = json[i];
    if (sides.size() != 4) return false;
    for (JsonVariantConst side : sides) {
      if (!side.is<int>()) return false;
    }
    const Box box = {sides[0], sides[1], sides[2], sides[3]};
    if (box.x < 0 || box.y < 0 || box.w < 0 || box.h < 0) return false;
    if (box.w > kScreenWidth - box.x || box.h > kScreenHeight - box.y) return false;
    out[i] = box;
  }
  return true;
}

bool readTheme(JsonObjectConst json, Theme& out) {
  return readColor(json["bg"], out.background) && readColor(json["top"], out.top) && readColor(json["x"], out.text) &&
         readColor(json["soft"], out.soft) && readColor(json["dim"], out.dim) && readColor(json["line"], out.line) &&
         readColor(json["link"], out.link) && readColor(json["soon"], out.soon) && readColor(json["now"], out.now) &&
         readColor(json["play"], out.playing) && readColor(json["pause"], out.paused);
}

bool readClock(JsonObjectConst json, Clock& out) {
  out.muted = json["m"] | false;
  return readText(json["x"], out.time) && readText(json["d"], out.date);
}

bool readClaude(JsonObjectConst json, ClaudeKind& out) { return readName(json["k"], kClaudeKinds, out); }

bool readMeeting(JsonObjectConst json, Meeting& out) {
  out.join = json["j"] | false;
  return readText(json["x"], out.title) && readText(json["w"], out.when) && readName(json["k"], kMeetKinds, out.kind);
}

bool readSong(JsonObjectConst json, Song& out) {
  out.playing = json["on"] | false;
  return readText(json["x"], out.text);
}

bool readButton(JsonObjectConst json, Button& out) {
  out.holds = json["h"] | false;
  return readColor(json["c"], out.color) && readColor(json["k"], out.ink) && readColor(json["b"], out.border) &&
         readText(json["l"], out.label) && readName(json["s"], kStatuses, out.status);
}

bool readIndex(JsonObjectConst json, int& out) {
  out = json["i"] | -1;
  return out >= 0 && out < kButtonCount;
}

bool readScreen(JsonObjectConst json, HostMsg& out) {
  JsonArrayConst buttons = json["buttons"];
  if (buttons.isNull() || buttons.size() > kButtonCount) return false;
  Screen& screen = out.screen;
  screen.rev = out.rev;
  for (JsonObjectConst item : buttons) {
    Button button;
    if (!readButton(item, button)) return false;
    screen.buttons.push_back(button);
  }
  return readLayout(json["boxes"], screen.layout) && readTheme(json["theme"], screen.theme) &&
         readClock(json["clock"], screen.clock) && readClaude(json["claude"], screen.claude) &&
         readMeeting(json["meet"], screen.meeting) && readSong(json["song"], screen.song);
}

bool readPart(JsonObjectConst json, HostMsg& out) {
  if (!readName(json["p"], kParts, out.part)) return false;
  JsonObjectConst value = json["v"];
  switch (out.part) {
    case Part::Clock: return readClock(value, out.screen.clock);
    case Part::Claude: return readClaude(value, out.screen.claude);
    case Part::Meeting: return readMeeting(value, out.screen.meeting);
    case Part::Song: return readSong(value, out.screen.song);
    case Part::Button: return readIndex(json, out.index) && readButton(value, out.button);
  }
  return false;
}

bool readIcon(JsonObjectConst json, HostMsg& out) {
  const char* pixels = json["px"];
  out.icon.size = json["s"] | 0;
  if (!pixels || !readIndex(json, out.index) || out.icon.size < 1 || out.icon.size > kLargestIcon) return false;
  const size_t bytes = out.icon.size * out.icon.size * 2;
  out.icon.pixels.reserve(bytes);
  return decodeBase64(pixels, out.icon.pixels) && out.icon.pixels.size() == bytes;
}

MsgType read(JsonObjectConst json, HostMsg& out) {
  const char* type = json["t"] | "";
  out.rev = json["rev"] | 0;
  if (strcmp(type, "ack") == 0) {
    out.n = json["n"] | 0;
    return MsgType::Ack;
  }
  if (strcmp(type, "ping") == 0) {
    out.count = json["count"] | 0;
    return MsgType::Ping;
  }
  if (strcmp(type, "screen") == 0 && readScreen(json, out)) return MsgType::Screen;
  if (strcmp(type, "part") == 0 && readPart(json, out)) return MsgType::Part;
  if (strcmp(type, "icon") == 0 && readIcon(json, out)) return MsgType::Icon;
  return MsgType::Invalid;
}

}

std::string sealed(const std::string& json) {
  return json + "\t" + checksum(json.data(), json.size());
}

HostMsg parseHost(const std::string& line) {
  HostMsg out;
  size_t tab = line.rfind('\t');
  if (tab == std::string::npos || line.compare(tab + 1, std::string::npos, checksum(line.data(), tab)) != 0) return out;
  JsonDocument doc;
  if (deserializeJson(doc, line.data(), tab)) return out;
  MsgType type = read(doc.as<JsonObjectConst>(), out);
  if (type == MsgType::Invalid) return HostMsg();
  out.type = type;
  return out;
}

std::string helloLine() {
  char json[64];
  snprintf(json, sizeof(json), "{\"t\":\"hello\",\"v\":3,\"w\":%d,\"h\":%d}", kScreenWidth, kScreenHeight);
  return sealed(json);
}

std::string pressLine(int n, int at, bool hold, int rev) {
  char json[96];
  snprintf(json, sizeof(json), "{\"t\":\"press\",\"n\":%d,\"at\":%d,\"hold\":%s,\"rev\":%d}", n, at, hold ? "true" : "false", rev);
  return sealed(json);
}
