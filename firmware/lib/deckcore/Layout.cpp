#include "Layout.h"

namespace {
// Presses near an edge can read this far outside the screen.
constexpr int kEdgeSlack = 15;

int nearestInside(int value, int size) {
  if (value < -kEdgeSlack || value >= size + kEdgeSlack) return -1;
  return value < 0 ? 0 : value >= size ? size - 1 : value;
}
}

int targetAt(const Layout& layout, int x, int y) {
  x = nearestInside(x, kScreenWidth);
  y = nearestInside(y, kScreenHeight);
  if (x < 0 || y < 0) return -1;
  for (int place = 0; place <= kClaude; place++) {
    const Box& box = layout[place];
    if (x >= box.x && x < box.x + box.w && y >= box.y && y < box.y + box.h) return place;
  }
  return -1;
}
