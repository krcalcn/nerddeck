#include <unity.h>

#include <string>

#include "FitText.h"
#include "Layout.h"
#include "PressQueue.h"
#include "Protocol.h"
#include "Session.h"
#include "TapDetector.h"

void setUp() {}
void tearDown() {}

static HostMsg parseSealed(const std::string& json) { return parseHost(sealed(json)); }

static const Layout kToday = {{{0, 148, 80, 92}, {80, 148, 80, 92}, {160, 148, 80, 92}, {240, 148, 80, 92},
                                {0, 50, 320, 70}, {210, 0, 110, 50}, {0, 0, 210, 50}, {0, 120, 320, 28}}};
// The song is hidden.
static const Layout kBigButtons = {{{0, 60, 160, 90}, {160, 60, 160, 90}, {0, 150, 160, 90}, {160, 150, 160, 90},
                                     {80, 0, 160, 60}, {240, 0, 80, 60}, {0, 0, 80, 60}, {0, 0, 0, 0}}};

void test_target_at_follows_the_layout() {
  TEST_ASSERT_EQUAL(0, targetAt(kToday, 0, 148));
  TEST_ASSERT_EQUAL(0, targetAt(kToday, 79, 239));
  TEST_ASSERT_EQUAL(1, targetAt(kToday, 80, 148));
  TEST_ASSERT_EQUAL(3, targetAt(kToday, 319, 239));
  TEST_ASSERT_EQUAL(kMeeting, targetAt(kToday, 0, 50));
  TEST_ASSERT_EQUAL(kMeeting, targetAt(kToday, 319, 119));
  TEST_ASSERT_EQUAL(kClaude, targetAt(kToday, 210, 0));
  TEST_ASSERT_EQUAL(kClaude, targetAt(kToday, 319, 49));
  TEST_ASSERT_EQUAL(0, targetAt(kBigButtons, 159, 149));
  TEST_ASSERT_EQUAL(2, targetAt(kBigButtons, 0, 150));
  TEST_ASSERT_EQUAL(kMeeting, targetAt(kBigButtons, 80, 0));
}

void test_target_at_ignores_the_clock_and_song() {
  TEST_ASSERT_EQUAL(-1, targetAt(kToday, 209, 10));
  TEST_ASSERT_EQUAL(-1, targetAt(kToday, 100, 130));
  TEST_ASSERT_EQUAL(-1, targetAt(kBigButtons, 0, 0));
}

void test_target_at_forgives_touches_read_just_off_the_screen() {
  TEST_ASSERT_EQUAL(3, targetAt(kToday, 331, 221));
  TEST_ASSERT_EQUAL(0, targetAt(kToday, -10, 200));
  TEST_ASSERT_EQUAL(1, targetAt(kToday, 100, 250));
  TEST_ASSERT_EQUAL(kClaude, targetAt(kToday, 325, -5));
  TEST_ASSERT_EQUAL(-1, targetAt(kToday, 336, 200));
  TEST_ASSERT_EQUAL(-1, targetAt(kToday, -17, 200));
  TEST_ASSERT_EQUAL(-1, targetAt(kToday, 100, 256));
}

// Feeds the same touch every 10 ms and returns the first tap that fires.
static Tap touch(TapDetector& d, uint32_t& now, int target, int samples, bool canHold = false) {
  Tap fired = {-1, false};
  for (int i = 0; i < samples; i++) {
    Tap tap = d.update(target, canHold, now);
    now += 10;
    if (tap.target >= 0) {
      TEST_ASSERT_EQUAL_MESSAGE(-1, fired.target, "fired twice");
      fired = tap;
    }
  }
  return fired;
}

void test_tap_fires_once_on_the_third_equal_sample() {
  TapDetector d;
  uint32_t now = 0;
  TEST_ASSERT_EQUAL(-1, touch(d, now, 2, 2).target);
  Tap tap = touch(d, now, 2, 1);
  TEST_ASSERT_EQUAL(2, tap.target);
  TEST_ASSERT_FALSE(tap.hold);
  TEST_ASSERT_EQUAL(-1, touch(d, now, 2, 200).target);
}

void test_tap_ignores_a_jittery_touch() {
  TapDetector d;
  for (int i = 0; i < 6; i++) TEST_ASSERT_EQUAL(-1, d.update(i % 2, false, i * 10).target);
}

void test_tap_rearms_only_after_five_empty_samples() {
  TapDetector d;
  uint32_t now = 0;
  touch(d, now, 2, 3);
  touch(d, now, -1, 4);
  TEST_ASSERT_EQUAL(-1, touch(d, now, 2, 3).target);
  touch(d, now, -1, 5);
  TEST_ASSERT_EQUAL(4, touch(d, now, 4, 3).target);
}

void test_a_holdable_button_taps_when_let_go() {
  TapDetector d;
  uint32_t now = 0;
  TEST_ASSERT_EQUAL(-1, touch(d, now, 1, 30, true).target);
  TEST_ASSERT_EQUAL(-1, touch(d, now, -1, 4).target);
  Tap tap = touch(d, now, -1, 1);
  TEST_ASSERT_EQUAL(1, tap.target);
  TEST_ASSERT_FALSE(tap.hold);
  TEST_ASSERT_EQUAL(-1, touch(d, now, -1, 50).target);
}

void test_a_short_brush_of_a_holdable_button_does_nothing() {
  TapDetector d;
  uint32_t now = 0;
  touch(d, now, 1, 2, true);
  TEST_ASSERT_EQUAL(-1, touch(d, now, -1, 20).target);
}

void test_a_hold_fires_at_600_ms_and_not_again_on_release() {
  TapDetector d;
  uint32_t now = 0;
  touch(d, now, 1, 3, true);
  TEST_ASSERT_EQUAL(-1, touch(d, now, 1, 59, true).target);
  Tap tap = touch(d, now, 1, 1, true);
  TEST_ASSERT_EQUAL(1, tap.target);
  TEST_ASSERT_TRUE(tap.hold);
  TEST_ASSERT_EQUAL(-1, touch(d, now, 1, 100, true).target);
  TEST_ASSERT_EQUAL(-1, touch(d, now, -1, 20).target);
}

void test_one_lost_sample_does_not_end_a_hold() {
  TapDetector d;
  uint32_t now = 0;
  touch(d, now, 1, 30, true);
  touch(d, now, -1, 1);
  TEST_ASSERT_TRUE(touch(d, now, 1, 40, true).hold);
}

void test_sliding_off_a_holdable_button_does_nothing() {
  TapDetector d;
  uint32_t now = 0;
  touch(d, now, 1, 10, true);
  TEST_ASSERT_EQUAL(-1, touch(d, now, 2, 100).target);
  TEST_ASSERT_EQUAL(-1, touch(d, now, -1, 20).target);
}

static int tenPerLetter(const std::string& text) {
  int letters = 0;
  for (char c : text) letters += (c & 0xC0) != 0x80;
  return letters * 10;
}

void test_fit_text() {
  TEST_ASSERT_EQUAL_STRING("Design", fitText("Design", 60, tenPerLetter).c_str());
  TEST_ASSERT_EQUAL_STRING("Desi..", fitText("Design review", 60, tenPerLetter).c_str());
  TEST_ASSERT_EQUAL_STRING("G\u00f6r\u00fc..", fitText("G\u00f6r\u00fc\u015fme", 60, tenPerLetter).c_str());
  TEST_ASSERT_EQUAL_STRING("Go..", fitText("Go to lunch", 50, tenPerLetter).c_str());
  TEST_ASSERT_EQUAL_STRING("", fitText("", 60, tenPerLetter).c_str());
  TEST_ASSERT_EQUAL_STRING("..", fitText("Design", 20, tenPerLetter).c_str());
}

void test_sealed_appends_the_standard_crc32() {
  TEST_ASSERT_EQUAL_STRING("{\"t\":\"ack\",\"n\":3}\tb2c4657c", sealed("{\"t\":\"ack\",\"n\":3}").c_str());
}

void test_board_lines_match_the_documented_format() {
  TEST_ASSERT_EQUAL_STRING(sealed("{\"t\":\"hello\",\"v\":3,\"w\":320,\"h\":240}").c_str(), helloLine().c_str());
  TEST_ASSERT_EQUAL_STRING(sealed("{\"t\":\"press\",\"n\":3,\"at\":1,\"hold\":true,\"rev\":7}").c_str(), pressLine(3, 1, true, 7).c_str());
}

void test_parse_rejects_noise_and_missing_checksums() {
  TEST_ASSERT_TRUE(parseHost("").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseHost("ets Jul 29 2019 12:21:46").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseHost("{\"t\":\"ack\",\"n\":3}").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseSealed("{\"t\":\"dance\"}").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseSealed("not json").type == MsgType::Invalid);
}

void test_parse_rejects_any_single_damaged_character() {
  const std::string good = sealed("{\"t\":\"ping\",\"rev\":7,\"count\":9}");
  TEST_ASSERT_TRUE(parseHost(good).type == MsgType::Ping);
  for (size_t i = 0; i < good.size(); i++) {
    std::string bad = good;
    bad[i] ^= 1;
    TEST_ASSERT_TRUE_MESSAGE(parseHost(bad).type == MsgType::Invalid, bad.c_str());
  }
}

void test_parse_ack_and_ping() {
  HostMsg ack = parseSealed("{\"t\":\"ack\",\"n\":3}");
  TEST_ASSERT_TRUE(ack.type == MsgType::Ack);
  TEST_ASSERT_EQUAL(3, ack.n);
  HostMsg ping = parseSealed("{\"t\":\"ping\",\"rev\":7,\"count\":9}");
  TEST_ASSERT_TRUE(ping.type == MsgType::Ping);
  TEST_ASSERT_EQUAL(7, ping.rev);
  TEST_ASSERT_EQUAL(9, ping.count);
}

static const std::string kClockJson = R"({"x":"14:32","d":"Sat 26 Dec","m":true})";
static const std::string kMeetJson = R"({"x":"Design review","w":"in 4 min","k":"soon","j":true})";
static const std::string kSongJson = R"({"x":"Artist - Song","on":true})";
static const std::string kButtonJson = R"({"l":"Spotify","c":"15803D","k":"102030","b":"405060","s":"none","h":true})";

static const std::string kBoxesJson =
    "[[0,148,80,92],[80,148,80,92],[160,148,80,92],[240,148,80,92],[0,50,320,70],[210,0,110,50],[0,0,210,50],[0,0,0,0]]";
static const std::string kThemeJson =
    R"({"bg":"000001","top":"000002","x":"000003","soft":"000004","dim":"000005","line":"000006",)"
    R"("link":"000007","soon":"000008","now":"000009","play":"00000A","pause":"00000B"})";

static std::string screenJson(const std::string& buttons, const std::string& boxes = kBoxesJson,
                              const std::string& theme = kThemeJson) {
  return R"({"t":"screen","rev":7,"boxes":)" + boxes + R"(,"theme":)" + theme + R"(,"clock":)" + kClockJson + R"(,"claude":{"k":"needs"},"meet":)" + kMeetJson +
         R"(,"song":)" + kSongJson + R"(,"buttons":[)" + buttons + "]}";
}

static HostMsg parsePart(const std::string& name, const std::string& value, const std::string& extra = "") {
  return parseSealed(R"({"t":"part","rev":7,"p":")" + name + "\"" + extra + R"(,"v":)" + value + "}");
}

void test_parse_screen() {
  HostMsg m = parseSealed(screenJson(kButtonJson));
  TEST_ASSERT_TRUE(m.type == MsgType::Screen);
  TEST_ASSERT_EQUAL(7, m.screen.rev);
  TEST_ASSERT_EQUAL_STRING("14:32", m.screen.clock.time.c_str());
  TEST_ASSERT_EQUAL_STRING("Sat 26 Dec", m.screen.clock.date.c_str());
  TEST_ASSERT_TRUE(m.screen.clock.muted);
  TEST_ASSERT_TRUE(m.screen.claude == ClaudeKind::Needs);
  TEST_ASSERT_EQUAL_STRING("Design review", m.screen.meeting.title.c_str());
  TEST_ASSERT_EQUAL_STRING("in 4 min", m.screen.meeting.when.c_str());
  TEST_ASSERT_TRUE(m.screen.meeting.kind == MeetKind::Soon);
  TEST_ASSERT_TRUE(m.screen.meeting.join);
  TEST_ASSERT_EQUAL_STRING("Artist - Song", m.screen.song.text.c_str());
  TEST_ASSERT_TRUE(m.screen.song.playing);
  TEST_ASSERT_EQUAL(1, m.screen.buttons.size());
  TEST_ASSERT_EQUAL_STRING("Spotify", m.screen.buttons[0].label.c_str());
  TEST_ASSERT_EQUAL_HEX32(0x15803D, m.screen.buttons[0].color);
  TEST_ASSERT_EQUAL_HEX32(0x102030, m.screen.buttons[0].ink);
  TEST_ASSERT_EQUAL_HEX32(0x405060, m.screen.buttons[0].border);
  TEST_ASSERT_TRUE(m.screen.buttons[0].holds);
  TEST_ASSERT_EQUAL(80, m.screen.layout[1].x);
  TEST_ASSERT_EQUAL(210, m.screen.layout[kClaude].x);
  TEST_ASSERT_EQUAL(50, m.screen.layout[kClock].h);
  TEST_ASSERT_EQUAL(0, m.screen.layout[kSong].w);
  const Theme& t = m.screen.theme;
  const uint32_t colors[] = {t.background, t.top, t.text, t.soft, t.dim, t.line, t.link, t.soon, t.now, t.playing, t.paused};
  for (int i = 0; i < 11; i++) TEST_ASSERT_EQUAL_HEX32(i + 1, colors[i]);
}

void test_parse_rejects_a_broken_layout_or_theme() {
  const auto withBox = [](const std::string& box) {
    std::string boxes = kBoxesJson;
    return parseSealed(screenJson("", boxes.replace(boxes.find("[0,50,320,70]"), 13, box))).type;
  };
  TEST_ASSERT_TRUE(withBox("[0,50,320,70]") == MsgType::Screen);
  TEST_ASSERT_TRUE(withBox("[0,50,321,70]") == MsgType::Invalid);
  TEST_ASSERT_TRUE(withBox("[0,200,320,70]") == MsgType::Invalid);
  TEST_ASSERT_TRUE(withBox("[-1,50,320,70]") == MsgType::Invalid);
  TEST_ASSERT_TRUE(withBox("[0,50,320]") == MsgType::Invalid);
  TEST_ASSERT_TRUE(withBox("[0,50,\"a\",70]") == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseSealed(screenJson("", "[[0,0,80,60]]")).type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseSealed(screenJson("", kBoxesJson, R"({"bg":"000000"})")).type == MsgType::Invalid);
}

void test_parse_rejects_a_broken_screen() {
  const std::string b = kButtonJson;
  TEST_ASSERT_TRUE(parseSealed(screenJson(b + "," + b + "," + b + "," + b)).type == MsgType::Screen);
  TEST_ASSERT_TRUE(parseSealed(screenJson(b + "," + b + "," + b + "," + b + "," + b)).type == MsgType::Invalid);
  std::string noSong = screenJson(b);
  noSong.replace(noSong.find("\"song\""), 6, "\"sung\"");
  TEST_ASSERT_TRUE(parseSealed(noSong).type == MsgType::Invalid);
}

void test_parse_each_part() {
  HostMsg clock = parsePart("clock", kClockJson);
  TEST_ASSERT_TRUE(clock.type == MsgType::Part && clock.part == Part::Clock);
  TEST_ASSERT_EQUAL_STRING("14:32", clock.screen.clock.time.c_str());
  HostMsg meet = parsePart("meet", kMeetJson);
  TEST_ASSERT_TRUE(meet.type == MsgType::Part && meet.part == Part::Meeting && meet.screen.meeting.join);
  HostMsg song = parsePart("song", R"({"x":"","on":false})");
  TEST_ASSERT_TRUE(song.type == MsgType::Part && song.part == Part::Song);
  TEST_ASSERT_EQUAL_STRING("", song.screen.song.text.c_str());
  const char* claudeNames[] = {"none", "needs", "done", "working"};
  const ClaudeKind claudeKinds[] = {ClaudeKind::None, ClaudeKind::Needs, ClaudeKind::Done, ClaudeKind::Working};
  for (int i = 0; i < 4; i++) {
    HostMsg m = parsePart("claude", std::string(R"({"k":")") + claudeNames[i] + "\"}");
    TEST_ASSERT_TRUE(m.type == MsgType::Part && m.part == Part::Claude && m.screen.claude == claudeKinds[i]);
  }
  const char* meetNames[] = {"normal", "soon", "now", "dim"};
  const MeetKind meetKinds[] = {MeetKind::Normal, MeetKind::Soon, MeetKind::Now, MeetKind::Dim};
  for (int i = 0; i < 4; i++) {
    HostMsg m = parsePart("meet", std::string(R"({"x":"A","w":"","k":")") + meetNames[i] + "\",\"j\":false}");
    TEST_ASSERT_TRUE(m.type == MsgType::Part && m.screen.meeting.kind == meetKinds[i]);
  }
}

void test_parse_button_reads_every_status() {
  const char* names[] = {"none", "running", "done", "failed", "on", "confirm"};
  const Status values[] = {Status::None, Status::Running, Status::Done, Status::Failed, Status::On, Status::Confirm};
  for (int i = 0; i < 6; i++) {
    HostMsg m = parsePart("button", std::string(R"({"l":"Mic","c":"FF0000","k":"FFFFFF","b":"FF0000","s":")") + names[i] + "\",\"h\":false}", ",\"i\":3");
    TEST_ASSERT_TRUE(m.type == MsgType::Part && m.part == Part::Button);
    TEST_ASSERT_EQUAL(3, m.index);
    TEST_ASSERT_TRUE(m.button.status == values[i]);
    TEST_ASSERT_FALSE(m.button.holds);
  }
}

void test_parse_rejects_broken_parts() {
  TEST_ASSERT_TRUE(parsePart("weather", kClockJson).type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parsePart("clock", R"({"d":"Sat 26 Dec","m":true})").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parsePart("claude", R"({"k":"asleep"})").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parsePart("meet", R"({"x":"A","w":"","k":"later","j":false})").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parsePart("button", kButtonJson, ",\"i\":4").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parsePart("button", kButtonJson).type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parsePart("button", R"({"l":"X","c":"red","k":"FFFFFF","b":"FFFFFF","s":"none","h":false})", ",\"i\":0").type == MsgType::Invalid);
}

void test_parse_icon_needs_as_many_pixels_as_its_size() {
  std::string px;
  for (int i = 0; i < 1066; i++) px += "AQID";
  const auto parseIcon = [](const std::string& size, const std::string& pixels) {
    return parseSealed("{\"t\":\"icon\",\"rev\":7,\"i\":2,\"s\":" + size + ",\"px\":\"" + pixels + "\"}");
  };
  HostMsg m = parseIcon("40", px + "BAU=");
  TEST_ASSERT_TRUE(m.type == MsgType::Icon);
  TEST_ASSERT_EQUAL(2, m.index);
  TEST_ASSERT_EQUAL(40, m.icon.size);
  TEST_ASSERT_EQUAL(3200, m.icon.pixels.size());
  TEST_ASSERT_EQUAL(1, m.icon.pixels[0]);
  TEST_ASSERT_EQUAL(3, m.icon.pixels[3197]);
  TEST_ASSERT_EQUAL(4, m.icon.pixels[3198]);
  TEST_ASSERT_EQUAL(5, m.icon.pixels[3199]);
  TEST_ASSERT_EQUAL(1, parseIcon("1", "AQI=").icon.size);
  TEST_ASSERT_TRUE(parseIcon("40", px).type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseIcon("28", px + "BAU=").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseIcon("40", px + "B!U=").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseIcon("0", "").type == MsgType::Invalid);
  TEST_ASSERT_TRUE(parseIcon("41", px + "BAU=").type == MsgType::Invalid);
}

void test_press_is_resent_every_250_ms_until_acked() {
  PressQueue q;
  TEST_ASSERT_EQUAL_STRING("", q.due(0).c_str());
  q.add(4, true, 7, 1000);
  TEST_ASSERT_EQUAL_STRING(pressLine(1, 4, true, 7).c_str(), q.due(1000).c_str());
  TEST_ASSERT_EQUAL_STRING("", q.due(1249).c_str());
  TEST_ASSERT_EQUAL_STRING(pressLine(1, 4, true, 7).c_str(), q.due(1250).c_str());
  q.ack(9);
  TEST_ASSERT_EQUAL_STRING(pressLine(1, 4, true, 7).c_str(), q.due(1500).c_str());
  q.ack(1);
  TEST_ASSERT_EQUAL_STRING("", q.due(1750).c_str());
}

void test_press_expires_two_seconds_after_the_tap() {
  PressQueue q;
  q.add(4, true, 7, 1000);
  TEST_ASSERT_TRUE(q.due(2999) != "");
  TEST_ASSERT_EQUAL_STRING("", q.due(3000).c_str());
  TEST_ASSERT_EQUAL_STRING("", q.due(9000).c_str());
}

void test_presses_wait_their_turn_and_a_fifth_is_dropped() {
  PressQueue q;
  for (int tile = 0; tile < 5; tile++) q.add(tile, false, 7, 1000);
  for (int tile = 0; tile < 4; tile++) {
    TEST_ASSERT_EQUAL_STRING(pressLine(tile + 1, tile, false, 7).c_str(), q.due(1000).c_str());
    q.ack(tile + 1);
  }
  TEST_ASSERT_EQUAL_STRING("", q.due(1000).c_str());
}

void test_press_timing_survives_the_clock_wrapping() {
  PressQueue q;
  q.add(0, false, 7, 0xFFFFFF00u);
  TEST_ASSERT_TRUE(q.due(0xFFFFFF00u) != "");
  TEST_ASSERT_EQUAL_STRING("", q.due(0xFFFFFFF0u).c_str());
  TEST_ASSERT_TRUE(q.due(0x00000000u) != "");
}

static HostMsg screenMessage(int rev, int buttons) {
  HostMsg m;
  m.type = MsgType::Screen;
  m.rev = m.screen.rev = rev;
  m.screen.buttons.resize(buttons);
  return m;
}

static HostMsg buttonMessage(MsgType type, int rev, int index) {
  HostMsg m;
  m.type = type;
  m.part = Part::Button;
  m.rev = rev;
  m.index = index;
  if (type == MsgType::Icon) m.icon = {2, {1, 2, 3, 4, 5, 6, 7, 8}};
  m.button.label = "New";
  return m;
}

static HostMsg pingMessage(int rev, int count) {
  HostMsg m;
  m.type = MsgType::Ping;
  m.rev = rev;
  m.count = count;
  return m;
}

void test_session_says_hello_every_two_seconds_until_a_screen_arrives() {
  Session s;
  TEST_ASSERT_FALSE(s.online());
  TEST_ASSERT_TRUE(s.takeHello(0));
  TEST_ASSERT_FALSE(s.takeHello(1999));
  TEST_ASSERT_TRUE(s.takeHello(2000));
  TEST_ASSERT_TRUE(s.apply(screenMessage(7, 4), 2100).kind == Change::Screen);
  TEST_ASSERT_TRUE(s.online());
  TEST_ASSERT_FALSE(s.takeHello(5000));
}

void test_session_goes_offline_after_six_silent_seconds() {
  Session s;
  s.apply(screenMessage(7, 4), 1000);
  s.apply(pingMessage(7, 1), 3000);
  TEST_ASSERT_FALSE(s.expire(8999));
  TEST_ASSERT_TRUE(s.expire(9000));
  TEST_ASSERT_FALSE(s.expire(9001));
  TEST_ASSERT_FALSE(s.online());
  TEST_ASSERT_TRUE(s.takeHello(9001));
}

void test_session_updates_buttons_and_icons_of_the_current_screen_only() {
  Session s;
  s.apply(screenMessage(7, 4), 0);
  Change change = s.apply(buttonMessage(MsgType::Part, 7, 2), 0);
  TEST_ASSERT_TRUE(change.kind == Change::Part);
  TEST_ASSERT_EQUAL(2, change.index);
  TEST_ASSERT_EQUAL_STRING("New", s.screen().buttons[2].label.c_str());
  TEST_ASSERT_TRUE(s.apply(buttonMessage(MsgType::Icon, 7, 3), 0).kind == Change::Part);
  TEST_ASSERT_EQUAL(8, s.icon(3).pixels.size());
  TEST_ASSERT_TRUE(s.apply(buttonMessage(MsgType::Part, 6, 1), 0).kind == Change::None);
  TEST_ASSERT_EQUAL_STRING("", s.screen().buttons[1].label.c_str());
}

void test_session_updates_the_other_parts() {
  Session s;
  s.apply(screenMessage(7, 4), 0);
  HostMsg m;
  m.type = MsgType::Part;
  m.rev = 7;
  m.part = Part::Clock;
  m.screen.clock.time = "14:33";
  TEST_ASSERT_TRUE(s.apply(m, 0).part == Part::Clock);
  m.part = Part::Claude;
  m.screen.claude = ClaudeKind::Done;
  s.apply(m, 0);
  m.part = Part::Meeting;
  m.screen.meeting.title = "Lunch";
  s.apply(m, 0);
  m.part = Part::Song;
  m.screen.song.text = "Song";
  s.apply(m, 0);
  TEST_ASSERT_EQUAL_STRING("14:33", s.screen().clock.time.c_str());
  TEST_ASSERT_TRUE(s.screen().claude == ClaudeKind::Done);
  TEST_ASSERT_EQUAL_STRING("Lunch", s.screen().meeting.title.c_str());
  TEST_ASSERT_EQUAL_STRING("Song", s.screen().song.text.c_str());
  TEST_ASSERT_EQUAL(4, s.screen().buttons.size());
  s.apply(pingMessage(7, 5), 0);
  s.takeHello(0);
  TEST_ASSERT_FALSE(s.takeHello(1));
}

void test_session_ignores_updates_for_buttons_the_screen_does_not_have() {
  Session s;
  s.apply(screenMessage(7, 2), 0);
  TEST_ASSERT_TRUE(s.apply(buttonMessage(MsgType::Part, 7, 2), 0).kind == Change::None);
}

void test_session_new_screen_clears_old_icons() {
  Session s;
  s.apply(screenMessage(7, 4), 0);
  s.apply(buttonMessage(MsgType::Icon, 7, 3), 0);
  s.apply(screenMessage(8, 4), 0);
  TEST_ASSERT_EQUAL(0, s.icon(3).pixels.size());
}

void test_session_asks_for_the_screen_again_when_a_message_was_lost() {
  Session s;
  s.takeHello(0);
  s.apply(screenMessage(7, 4), 100);
  s.apply(buttonMessage(MsgType::Icon, 7, 0), 100);
  s.apply(pingMessage(7, 2), 200);
  TEST_ASSERT_FALSE(s.takeHello(200));
  s.apply(pingMessage(7, 3), 300);
  TEST_ASSERT_TRUE(s.takeHello(300));
  TEST_ASSERT_FALSE(s.takeHello(301));
  TEST_ASSERT_TRUE(s.online());
  s.apply(pingMessage(8, 2), 400);
  TEST_ASSERT_TRUE(s.takeHello(400));
}

int main() {
  UNITY_BEGIN();
  RUN_TEST(test_target_at_follows_the_layout);
  RUN_TEST(test_target_at_ignores_the_clock_and_song);
  RUN_TEST(test_target_at_forgives_touches_read_just_off_the_screen);
  RUN_TEST(test_tap_fires_once_on_the_third_equal_sample);
  RUN_TEST(test_tap_ignores_a_jittery_touch);
  RUN_TEST(test_tap_rearms_only_after_five_empty_samples);
  RUN_TEST(test_a_holdable_button_taps_when_let_go);
  RUN_TEST(test_a_short_brush_of_a_holdable_button_does_nothing);
  RUN_TEST(test_a_hold_fires_at_600_ms_and_not_again_on_release);
  RUN_TEST(test_one_lost_sample_does_not_end_a_hold);
  RUN_TEST(test_sliding_off_a_holdable_button_does_nothing);
  RUN_TEST(test_fit_text);
  RUN_TEST(test_sealed_appends_the_standard_crc32);
  RUN_TEST(test_board_lines_match_the_documented_format);
  RUN_TEST(test_parse_rejects_noise_and_missing_checksums);
  RUN_TEST(test_parse_rejects_any_single_damaged_character);
  RUN_TEST(test_parse_ack_and_ping);
  RUN_TEST(test_parse_screen);
  RUN_TEST(test_parse_rejects_a_broken_screen);
  RUN_TEST(test_parse_rejects_a_broken_layout_or_theme);
  RUN_TEST(test_parse_each_part);
  RUN_TEST(test_parse_button_reads_every_status);
  RUN_TEST(test_parse_rejects_broken_parts);
  RUN_TEST(test_parse_icon_needs_as_many_pixels_as_its_size);
  RUN_TEST(test_press_is_resent_every_250_ms_until_acked);
  RUN_TEST(test_press_expires_two_seconds_after_the_tap);
  RUN_TEST(test_presses_wait_their_turn_and_a_fifth_is_dropped);
  RUN_TEST(test_press_timing_survives_the_clock_wrapping);
  RUN_TEST(test_session_says_hello_every_two_seconds_until_a_screen_arrives);
  RUN_TEST(test_session_goes_offline_after_six_silent_seconds);
  RUN_TEST(test_session_updates_buttons_and_icons_of_the_current_screen_only);
  RUN_TEST(test_session_updates_the_other_parts);
  RUN_TEST(test_session_ignores_updates_for_buttons_the_screen_does_not_have);
  RUN_TEST(test_session_new_screen_clears_old_icons);
  RUN_TEST(test_session_asks_for_the_screen_again_when_a_message_was_lost);
  return UNITY_END();
}
