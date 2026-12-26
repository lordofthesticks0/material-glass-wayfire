#pragma once

#include "spring.hpp"
#include <vector>

namespace mg_overview
{

struct layout_item_input_t
{
    double natural_w = 800.0;
    double natural_h = 600.0;
};

struct strip_layout_t
{
    frect_t strip_bar_rect;          // Background pill bar behind thumbnails
    std::vector<frect_t> ws_rects;   // Miniature preview rect for each workspace 0..count-1
    frect_t add_btn_rect;            // '+' New Workspace button rect (w == 0 if at max)
    bool has_add_btn = false;
    frect_t stage_rect;              // Available area below the strip for window spread
};

// Computes the top workspace strip geometry and remaining main window spread stage.
strip_layout_t compute_strip_and_stage(
    double screen_w, double screen_h,
    int ws_count, int max_ws_count);

// Computes balanced, aspect-ratio-preserving rounded card rects for windows in one workspace.
// Returns one frect_t per input item, centered cleanly within stage_rect.
std::vector<frect_t> compute_workspace_spread(
    const std::vector<layout_item_input_t>& items,
    const frect_t& stage_rect,
    double spacing = 32.0);

} // namespace mg_overview
