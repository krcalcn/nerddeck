#define LGFX_USE_V1
#define LGFX_AUTODETECT
#include <Arduino.h>
#include <LovyanGFX.hpp>
#include <LGFX_AUTODETECT.hpp>
#include <Preferences.h>

#include "FitText.h"
#include "Layout.h"
#include "PressQueue.h"
#include "Protocol.h"
#include "Session.h"
#include "TapDetector.h"

#include "../fonts/generated/NotoBold18.h"
#include "../fonts/generated/NotoBold22.h"
#include "../fonts/generated/NotoBold28.h"
#include "../fonts/generated/NotoBold40.h"
#include "../fonts/generated/NotoBold60.h"
#include "../fonts/generated/NotoMedium12.h"
#include "../fonts/generated/NotoMedium14.h"
#include "../fonts/generated/NotoMedium18.h"

namespace {

constexpr uint32_t kBaud = 460800;
constexpr size_t kReceiveBuffer = 8192;
constexpr size_t kLongestLine = 6144;
constexpr int kBootButton = 0;
constexpr uint32_t kTouchEveryMs = 10;
constexpr uint32_t kFlashMs = 150;
constexpr uint32_t kHoldToCalibrateMs = 2000;
constexpr uint32_t kBlinkMs = 800;

constexpr uint32_t kBlack = 0x000000u;
constexpr uint32_t kWhite = 0xFFFFFFu;
constexpr uint32_t kMuted = 0xB91C1Cu;
constexpr uint32_t kClaudeNeeds = 0x854F0Bu;
constexpr uint32_t kClaudeDone = 0x15803Du;
constexpr uint32_t kClaudeWorking = 0x185FA5u;
constexpr uint32_t kRunning = 0x3B82F6u;

// Icon pixels of this color (magenta) are transparent.
constexpr uint16_t kTransparent = 0xF81F;

LGFX lcd;
Preferences prefs;
Session session;
PressQueue presses;
TapDetector taps;
std::string line;
bool skippingLine = false;
int flashing = -1;
uint32_t flashedAt = 0;
bool blinkOn = true;
uint32_t blinkedAt = 0;

constexpr int kMargin = 10;

const Theme& theme() { return session.screen().theme; }

const Box& boxOf(int place) { return session.screen().layout[place]; }

// Draws off screen first so that changing text does not flicker. The drawing
// function gets the canvas and where the box's corner is on it.
template <typename Draw>
void paint(const Box& box, uint32_t background, Draw draw) {
  LGFX_Sprite canvas(&lcd);
  canvas.setColorDepth(16);
  if (canvas.createSprite(box.w, box.h)) {
    canvas.fillScreen(background);
    draw(canvas, 0, 0);
    canvas.pushSprite(box.x, box.y);
    return;
  }
  lcd.setClipRect(box.x, box.y, box.w, box.h);
  lcd.fillRect(box.x, box.y, box.w, box.h, background);
  draw(lcd, box.x, box.y);
  lcd.clearClipRect();
}

struct Face {
  const lgfx::GFXfont* font;
  int capHeight;
};

const Face kMedium12 = {&NotoMedium12, 9};
const Face kMedium14 = {&NotoMedium14, 10};
const Face kMedium18 = {&NotoMedium18, 13};
const Face kBold18 = {&NotoBold18, 13};
const Face kBold22 = {&NotoBold22, 16};
const Face kBold28 = {&NotoBold28, 20};
const Face kBold40 = {&NotoBold40, 29};
const Face kBold60 = {&NotoBold60, 43};

// Uses the first face that fits, and shortens the text if none does. The y given
// is the middle of the capital letters, so accents do not shift the line.
void write(LovyanGFX& g, const std::string& text, int x, int y, int maxWidth, std::initializer_list<Face> faces,
           uint32_t color, textdatum_t datum = textdatum_t::baseline_left) {
  int capHeight = 0;
  for (const Face& face : faces) {
    g.setFont(face.font);
    capHeight = face.capHeight;
    if (g.textWidth(text.c_str()) <= maxWidth) break;
  }
  g.setTextColor(color);
  g.setTextDatum(datum);
  std::string fitted = fitText(text, maxWidth, [&g](const std::string& part) { return g.textWidth(part.c_str()); });
  g.drawString(fitted.c_str(), x, y + capHeight / 2);
}

void drawClock() {
  const Box& box = boxOf(kClock);
  const Clock& clock = session.screen().clock;
  paint(box, clock.muted ? kMuted : theme().top, [&](LovyanGFX& g, int x, int y) {
    const uint32_t color = clock.muted ? kWhite : theme().text;
    const auto writeDate = [&](int left, int middle, int width) {
      if (clock.muted) {
        write(g, "MUTED", left, middle, width, {kBold18}, kWhite);
      } else {
        write(g, clock.date, left, middle, width, {kMedium14, kMedium12}, theme().soft);
      }
    };
    if (box.h >= 80) {
      write(g, clock.time, x + kMargin, y + 33, box.w - 2 * kMargin, {kBold60}, color);
      writeDate(x + kMargin + 3, y + 73, box.w - 2 * kMargin);
    } else if (box.w >= 200) {
      write(g, clock.time, x + kMargin, y + box.h / 2, 84, {kBold28}, color);
      writeDate(x + 102, y + box.h / 2, box.w - 106);
    } else {
      const int margin = box.w < 100 ? 5 : kMargin;
      write(g, clock.time, x + margin, y + 20, box.w - 2 * margin, {kBold28, kBold22}, color);
      writeDate(x + margin, y + 45, box.w - 2 * margin);
    }
  });
}

void drawClaude() {
  const Box& box = boxOf(kClaude);
  const bool besideClock = box.y == boxOf(kClock).y;
  const bool onRed = besideClock && session.screen().clock.muted;
  paint(box, onRed ? kMuted : besideClock ? theme().top : theme().background, [&](LovyanGFX& g, int x, int y) {
    uint32_t fill = 0;
    const char* text = "";
    switch (session.screen().claude) {
      case ClaudeKind::None: return;
      case ClaudeKind::Needs: fill = kClaudeNeeds; text = "Needs you"; break;
      case ClaudeKind::Done: fill = kClaudeDone; text = "Done"; break;
      case ClaudeKind::Working: fill = kClaudeWorking; text = "Working"; break;
    }
    const bool filled = session.screen().claude != ClaudeKind::Needs || blinkOn;
    const int margin = box.w < 100 ? 3 : 7;
    const int width = box.w - 2 * margin, height = min(box.h - 18, 42);
    if (filled) g.fillRoundRect(x + margin, y + (box.h - height) / 2, width, height, 8, fill);
    write(g, text, x + box.w / 2, y + box.h / 2, width - 2, {kMedium14, kMedium12}, filled || onRed ? kWhite : theme().text,
          textdatum_t::baseline_center);
  });
}

void drawMeeting() {
  const Box& box = boxOf(kMeeting);
  paint(box, theme().background, [&](LovyanGFX& g, int x, int y) {
    const Meeting& meeting = session.screen().meeting;
    uint32_t color = theme().text;
    if (meeting.kind == MeetKind::Soon) color = theme().soon;
    if (meeting.kind == MeetKind::Now) color = theme().now;
    if (meeting.kind == MeetKind::Dim) color = theme().dim;
    const uint32_t titleColor = meeting.kind == MeetKind::Dim ? theme().dim : theme().text;
    const int left = x + kMargin, right = x + box.w - kMargin, width = box.w - 2 * kMargin, middle = y + box.h / 2;
    if (box.h >= 80) {
      const bool wide = box.w >= 200;
      write(g, meeting.title, left, y + 20, width, {kBold18}, titleColor);
      if (wide) {
        write(g, meeting.when, left, middle, width, {kBold40, kBold28, kMedium18}, color);
      } else {
        write(g, meeting.when, left, middle, width, {kMedium18, kMedium14}, color);
      }
      if (meeting.join) write(g, "tap: join", left, y + box.h - 18, width, {kMedium14}, theme().link);
    } else {
      const bool joinFits = box.w >= 300;
      write(g, meeting.title, left, middle - 14, width, {kBold18}, titleColor);
      write(g, meeting.when, left, middle + 14, joinFits ? width - 80 : width, {kMedium18, kMedium14}, color);
      if (meeting.join && joinFits) {
        write(g, "tap: join", right, middle + 14, 80, {kMedium14}, theme().link, textdatum_t::baseline_right);
      }
    }
    g.drawFastHLine(x, y + box.h - 1, box.w, theme().line);
  });
}

void drawSong() {
  const Box& box = boxOf(kSong);
  if (box.w == 0) return;
  paint(box, theme().background, [&](LovyanGFX& g, int x, int y) {
    const Song& song = session.screen().song;
    if (song.text.empty()) return;
    const uint32_t color = song.playing ? theme().playing : theme().paused;
    const int left = x + kMargin, middle = y + box.h / 2;
    if (song.playing) {
      g.fillTriangle(left, middle - 6, left, middle + 6, left + 9, middle, color);
    } else {
      g.fillRect(left, middle - 6, 3, 12, color);
      g.fillRect(left + 6, middle - 6, 3, 12, color);
    }
    write(g, song.text, left + 18, middle, box.w - 2 * kMargin - 18, {kMedium14}, color);
  });
}

template <typename Canvas>
void outline(Canvas& g, const Box& box, uint32_t color, int thickness = 3) {
  for (int i = 0; i < thickness; i++) g.drawRoundRect(box.x + i, box.y + i, box.w - 2 * i, box.h - 2 * i, 8 - i, color);
}

void drawIcon(LovyanGFX& g, const Icon& icon, int left, int top) {
  for (int i = 0; i < icon.size * icon.size; i++) {
    const uint16_t pixel = icon.pixels[2 * i] << 8 | icon.pixels[2 * i + 1];
    if (pixel != kTransparent) g.drawPixel(left + i % icon.size, top + i / icon.size, pixel);
  }
}

void drawButton(int index) {
  const Box& box = boxOf(index);
  paint(box, theme().background, [&](LovyanGFX& g, int x, int y) {
    const auto& buttons = session.screen().buttons;
    if (index >= static_cast<int>(buttons.size())) return;
    const Button& button = buttons[index];
    const Box face = {x + 2, y + 2, box.w - 4, box.h - 4};
    g.fillRoundRect(face.x, face.y, face.w, face.h, 8, button.color);
    if (button.border != button.color) outline(g, face, button.border, 1);

    // The label stays put while the icon is still on its way.
    const bool low = box.h < 80;
    const int iconSize = low ? 28 : kLargestIcon, gap = low ? 7 : 13;
    const Face& labelFace = box.w >= 150 ? kMedium18 : kMedium14;
    const int top = (box.h - iconSize - gap - labelFace.capHeight - 2) / 2;
    const Icon& icon = session.icon(index);
    drawIcon(g, icon, x + (box.w - icon.size) / 2, y + top);
    std::string label = button.label;
    if (button.status == Status::Confirm) label = "Tap again";
    if (button.status == Status::Failed) label = "Failed";
    write(g, label, x + box.w / 2, y + top + iconSize + gap + labelFace.capHeight / 2, face.w - 6, {labelFace}, button.ink,
          textdatum_t::baseline_center);
    if (button.status == Status::Running) outline(g, face, kRunning);
  });
}

void drawScreen() {
  flashing = -1;
  if (!session.online()) {
    lcd.fillScreen(theme().background);
    lcd.setTextColor(theme().text);
    lcd.setTextDatum(textdatum_t::middle_center);
    lcd.drawString("Waiting for Mac", kScreenWidth / 2, kScreenHeight / 2, &NotoMedium18);
    return;
  }
  drawClock();
  drawClaude();
  drawMeeting();
  drawSong();
  for (int i = 0; i < kButtonCount; i++) drawButton(i);
}

void redraw(int target) {
  if (target == kMeeting) {
    drawMeeting();
  } else if (target == kClaude) {
    drawClaude();
  } else {
    drawButton(target);
  }
}

void showTap(int target) {
  if (flashing >= 0) redraw(flashing);
  const Box& box = boxOf(target);
  outline(lcd, {box.x + 2, box.y + 2, box.w - 4, box.h - 4}, theme().text);
  flashing = target;
  flashedAt = millis();
}

void drawPart(Part part, int index) {
  int target = -1;
  switch (part) {
    case Part::Clock: drawClock(); break;
    case Part::Song: drawSong(); break;
    case Part::Claude: target = kClaude; break;
    case Part::Meeting: target = kMeeting; break;
    case Part::Button: target = index; break;
  }
  if (target < 0) return;
  if (target == flashing) flashing = -1;
  redraw(target);
}

void blinkClaude() {
  if (!session.online() || session.screen().claude != ClaudeKind::Needs || flashing == kClaude) return;
  if (millis() - blinkedAt < kBlinkMs) return;
  blinkedAt = millis();
  blinkOn = !blinkOn;
  drawClaude();
}

void sendLine(const std::string& text) {
  Serial.write(reinterpret_cast<const uint8_t*>(text.data()), text.size());
  Serial.write('\n');
}

void handleLine() {
  HostMsg message = parseHost(line);
  if (message.type == MsgType::Ack) presses.ack(message.n);
  const bool wasMuted = session.screen().clock.muted;
  Change change = session.apply(message, millis());
  if (change.kind == Change::Screen) drawScreen();
  if (change.kind == Change::Part) {
    drawPart(change.part, change.index);
    // The corner can share the clock's color.
    if (wasMuted != session.screen().clock.muted) drawClaude();
  }
}

void readSerial() {
  static uint8_t chunk[256];
  while (int available = Serial.available()) {
    size_t count = Serial.read(chunk, min<size_t>(available, sizeof(chunk)));
    for (size_t i = 0; i < count; i++) {
      if (chunk[i] == '\n') {
        if (!skippingLine) handleLine();
        line.clear();
        skippingLine = false;
      } else if (line.size() < kLongestLine) {
        line.push_back(static_cast<char>(chunk[i]));
      } else {
        skippingLine = true;
      }
    }
  }
}

void calibrate() {
  uint16_t values[8];
  lcd.fillScreen(kBlack);
  lcd.setTextColor(kWhite);
  lcd.setTextDatum(textdatum_t::middle_center);
  lcd.drawString("Press each corner marker", kScreenWidth / 2, kScreenHeight / 2, &NotoMedium14);
  lcd.calibrateTouch(values, TFT_ORANGE, TFT_BLACK, 20);
  prefs.putBytes("touchcal", values, sizeof(values));
}

void loadCalibration() {
  uint16_t values[8];
  if (prefs.isKey("touchcal") && prefs.getBytes("touchcal", values, sizeof(values)) == sizeof(values)) {
    lcd.setTouchCalibrate(values);
  } else {
    calibrate();
  }
}

void readTouch() {
  static uint32_t sampledAt = 0;
  if (millis() - sampledAt < kTouchEveryMs) return;
  sampledAt = millis();
  int x, y;
  const int target = lcd.getTouch(&x, &y) ? targetAt(session.screen().layout, x, y) : -1;
  const auto& buttons = session.screen().buttons;
  const bool isButton = target >= 0 && target < static_cast<int>(buttons.size());
  const Tap tap = taps.update(target, isButton && buttons[target].holds, millis());
  if (tap.target < 0 || !session.online()) return;
  if (tap.target < kButtonCount && tap.target >= static_cast<int>(buttons.size())) return;
  showTap(tap.target);
  presses.add(tap.target, tap.hold, session.screen().rev, millis());
}

void readBootButton() {
  static uint32_t heldSince = 0;
  if (digitalRead(kBootButton) == HIGH) {
    heldSince = 0;
    return;
  }
  if (heldSince == 0) heldSince = millis();
  if (millis() - heldSince < kHoldToCalibrateMs) return;
  heldSince = 0;
  calibrate();
  drawScreen();
}

}

void setup() {
  Serial.setRxBufferSize(kReceiveBuffer);
  Serial.begin(kBaud);
  line.reserve(kLongestLine);
  pinMode(kBootButton, INPUT_PULLUP);
  lcd.init();
  lcd.setRotation(1);
  if (lcd.width() < lcd.height()) lcd.setRotation(lcd.getRotation() ^ 1);
  lcd.setBrightness(200);
  prefs.begin("nerddeck", false);
  loadCalibration();
  drawScreen();
}

void loop() {
  readSerial();
  readTouch();
  readBootButton();
  if (session.expire(millis())) drawScreen();
  blinkClaude();
  if (session.takeHello(millis())) sendLine(helloLine());
  std::string press = presses.due(millis());
  if (!press.empty()) sendLine(press);
  if (flashing >= 0 && millis() - flashedAt >= kFlashMs) {
    int target = flashing;
    flashing = -1;
    if (session.online()) redraw(target);
  }
}
