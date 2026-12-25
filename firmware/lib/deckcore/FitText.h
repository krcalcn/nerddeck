#pragma once

#include <functional>
#include <string>

// Shortens UTF-8 text with ".." until it fits, never cutting inside a letter.
std::string fitText(const std::string& text, int maxWidth, const std::function<int(const std::string&)>& width);
