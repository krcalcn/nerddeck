#include "FitText.h"

namespace {
bool continuesLetter(char c) { return (c & 0xC0) == 0x80; }
}

std::string fitText(const std::string& text, int maxWidth, const std::function<int(const std::string&)>& width) {
  if (width(text) <= maxWidth) return text;
  std::string kept = text;
  while (!kept.empty()) {
    while (!kept.empty() && continuesLetter(kept.back())) kept.pop_back();
    if (!kept.empty()) kept.pop_back();
    while (!kept.empty() && kept.back() == ' ') kept.pop_back();
    if (width(kept + "..") <= maxWidth) break;
  }
  return kept + "..";
}
