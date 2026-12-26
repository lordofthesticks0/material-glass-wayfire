#include "layout.hpp"
#include <algorithm>
#include <cmath>
#include <limits>

namespace mg_overview
{

strip_layout_t compute_strip_and_stage(
    double screen_w, double screen_h,
    int ws_count, int max_ws_count)
{
    strip_layout_t out;
    ws_count = std::max(1, ws_count);
    out.has_add_btn = (ws_count < max_ws_count);

    const double aspect = (screen_h > 1.0) ? (screen_w / screen_h) : (16.0 / 9.0);

    // Strip sizing proportional to screen height, clamped to sleek Mission Control proportions
    const double top_margin = std::clamp(screen_h * 0.024, 16.0, 28.0);
    const double base_thumb_h = std::clamp(screen_h * 0.125, 86.0, 146.0);
    const double label_reserve = 34.0;
    const double gap = 16.0;
    const double bar_pad_x = 18.0;
    const double bar_pad_top = 14.0;
    const double bar_pad_bottom = 12.0;
    const double add_w_base = 52.0;

    // Fit thumbnails cleanly within 90% of screen width if many workspaces exist
    const double max_inner_w = std::max(240.0, screen_w * 0.90 - bar_pad_x * 2.0);
    double thumb_h = base_thumb_h;
    double thumb_w = thumb_h * aspect;
    double add_w = out.has_add_btn ? add_w_base : 0.0;

    double total_w = ws_count * thumb_w + std::max(0, ws_count - 1) * gap +
        (out.has_add_btn ? (gap + add_w) : 0.0);

    if (total_w > max_inner_w)
    {
        double avail_for_ws = max_inner_w - std::max(0, ws_count - 1) * gap -
            (out.has_add_btn ? (gap + std::min(add_w, 44.0)) : 0.0);
        add_w = out.has_add_btn ? std::min(add_w, 44.0) : 0.0;
        thumb_w = std::max(84.0, avail_for_ws / ws_count);
        thumb_h = thumb_w / aspect;
        total_w = ws_count * thumb_w + std::max(0, ws_count - 1) * gap +
            (out.has_add_btn ? (gap + add_w) : 0.0);
    }

    const double bar_w = total_w + bar_pad_x * 2.0;
    const double bar_h = bar_pad_top + thumb_h + label_reserve + bar_pad_bottom;
    const double bar_x = (screen_w - bar_w) * 0.5;
    const double bar_y = top_margin;

    out.strip_bar_rect = frect_t{bar_x, bar_y, bar_w, bar_h};

    double cur_x = bar_x + bar_pad_x;
    const double thumb_y = bar_y + bar_pad_top;
    out.ws_rects.reserve(ws_count);
    for (int i = 0; i < ws_count; ++i)
    {
        out.ws_rects.push_back(frect_t{cur_x, thumb_y, thumb_w, thumb_h});
        cur_x += thumb_w + gap;
    }

    if (out.has_add_btn)
    {
        out.add_btn_rect = frect_t{cur_x, thumb_y, add_w, thumb_h};
    }

    // Main stage below the workspace strip with generous breathing room
    const double stage_top = bar_y + bar_h + std::clamp(screen_h * 0.028, 18.0, 32.0);
    const double stage_bottom_margin = std::clamp(screen_h * 0.055, 36.0, 64.0);
    const double stage_side_margin = std::clamp(screen_w * 0.052, 40.0, 88.0);

    out.stage_rect = frect_t{
        stage_side_margin,
        stage_top,
        std::max(160.0, screen_w - stage_side_margin * 2.0),
        std::max(140.0, screen_h - stage_top - stage_bottom_margin)
    };

    return out;
}

std::vector<frect_t> compute_workspace_spread(
    const std::vector<layout_item_input_t>& items,
    const frect_t& stage,
    double spacing)
{
    const int n = static_cast<int>(items.size());
    std::vector<frect_t> result(n);
    if (n == 0)
    {
        return result;
    }

    // Reserve space below each card for its title pill
    const double title_gap = 34.0;
    const double row_gap = spacing + title_gap;
    const double max_scale = (n == 1) ? 0.84 : 0.90;

    // Normalize natural dimensions defensively
    std::vector<double> nw(n), nh(n);
    for (int i = 0; i < n; ++i)
    {
        nw[i] = std::max(120.0, items[i].natural_w);
        nh[i] = std::max(90.0, items[i].natural_h);
    }

    // Try every feasible row count 1..n, partitioning items evenly across rows to
    // maximize the visual area / minimum scale while keeping rows tidy and balanced.
    double best_score = -1.0;
    std::vector<frect_t> best_rects(n);

    int max_rows = std::min(n, 4);
    if (n > 12) max_rows = std::min(n, 5);

    for (int rows = 1; rows <= max_rows; ++rows)
    {
        // Distribute n items across `rows` rows as evenly as possible (top rows get extras)
        std::vector<int> row_counts(rows, n / rows);
        int rem = n % rows;
        for (int r = 0; r < rem; ++r)
        {
            row_counts[r]++;
        }

        // Compute normalized row heights if each row has equal logical height H_row
        // First find the maximum uniform scale `s` that fits all rows inside `stage`
        // To handle mixed-aspect windows gracefully, we allow each row to scale to fit width,
        // and constrain total height <= stage.h.
        double avail_h = std::max(60.0, stage.h - (rows - 1) * row_gap - title_gap);

        // First pass: for each row, find its max natural height and sum of natural widths
        std::vector<double> row_sum_w(rows, 0.0);
        std::vector<double> row_max_h(rows, 0.0);
        int idx = 0;
        for (int r = 0; r < rows; ++r)
        {
            for (int c = 0; c < row_counts[r]; ++c, ++idx)
            {
                row_sum_w[r] += nw[idx];
                row_max_h[r] = std::max(row_max_h[r], nh[idx]);
            }
        }

        // Compute per-row width-limited scale, then cap by global height budget
        double sum_scaled_h = 0.0;
        std::vector<double> row_scale(rows, max_scale);
        for (int r = 0; r < rows; ++r)
        {
            double avail_w = std::max(60.0, stage.w - (row_counts[r] - 1) * spacing);
            double s_w = avail_w / std::max(1.0, row_sum_w[r]);
            row_scale[r] = std::min(max_scale, s_w);
            sum_scaled_h += row_max_h[r] * row_scale[r];
        }

        double h_factor = (sum_scaled_h > avail_h && sum_scaled_h > 1.0)
            ? (avail_h / sum_scaled_h)
            : 1.0;

        // Also harmonize row scales slightly so one row isn't absurdly larger than another
        double min_s = std::numeric_limits<double>::max();
        double total_area = 0.0;
        for (int r = 0; r < rows; ++r)
        {
            row_scale[r] *= h_factor;
            min_s = std::min(min_s, row_scale[r]);
        }

        // Clamp any row scale to at most 1.35x the smallest row scale for visual harmony
        double total_h = 0.0;
        for (int r = 0; r < rows; ++r)
        {
            row_scale[r] = std::min(row_scale[r], min_s * 1.35);
            total_h += row_max_h[r] * row_scale[r];
        }
        total_h += (rows - 1) * row_gap;

        std::vector<frect_t> candidate(n);
        double cur_y = stage.y + (stage.h - title_gap - total_h) * 0.5;
        idx = 0;
        for (int r = 0; r < rows; ++r)
        {
            double s = row_scale[r];
            double rh = row_max_h[r] * s;
            double rw = row_sum_w[r] * s + (row_counts[r] - 1) * spacing;
            double cur_x = stage.x + (stage.w - rw) * 0.5;

            for (int c = 0; c < row_counts[r]; ++c, ++idx)
            {
                double w = nw[idx] * s;
                double h = nh[idx] * s;
                double y = cur_y + (rh - h) * 0.5;
                candidate[idx] = frect_t{cur_x, y, w, h};
                total_area += w * h;
                cur_x += w + spacing;
            }
            cur_y += rh + row_gap;
        }

        // Score favors larger total visible window area and higher minimum scale
        double score = total_area * (0.65 + 0.35 * min_s);
        if (score > best_score)
        {
            best_score = score;
            best_rects = std::move(candidate);
        }
    }

    return best_rects;
}

} // namespace mg_overview
