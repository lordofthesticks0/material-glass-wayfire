#include "deco-theme.hpp"
#include <wayfire/core.hpp>
#include <wayfire/opengl.hpp>
#include <algorithm>
#include <cmath>

namespace mg_decor
{
namespace
{
inline double clamp01(double v)
{
    return std::max(0.0, std::min(1.0, v));
}

inline double lerp(double a, double b, double t)
{
    return a + (b - a) * t;
}

void add_top_rounded_rect_path(cairo_t *cr, double x, double y, double w, double h, double r)
{
    r = std::max(0.0, std::min(r, std::min(w * 0.5, h)));
    cairo_new_sub_path(cr);
    if (r > 0.5)
    {
        cairo_arc(cr, x + w - r, y + r, r, -M_PI * 0.5, 0.0);
        cairo_line_to(cr, x + w, y + h);
        cairo_line_to(cr, x, y + h);
        cairo_line_to(cr, x, y + r);
        cairo_arc(cr, x + r, y + r, r, M_PI, M_PI * 1.5);
    } else
    {
        cairo_rectangle(cr, x, y, w, h);
    }
    cairo_close_path(cr);
}

void add_rounded_rect_path(cairo_t *cr, double x, double y, double w, double h, double r)
{
    r = std::max(0.0, std::min(r, std::min(w * 0.5, h * 0.5)));
    cairo_new_sub_path(cr);
    cairo_arc(cr, x + w - r, y + r, r, -M_PI * 0.5, 0.0);
    cairo_arc(cr, x + w - r, y + h - r, r, 0.0, M_PI * 0.5);
    cairo_arc(cr, x + r, y + h - r, r, M_PI * 0.5, M_PI);
    cairo_arc(cr, x + r, y + r, r, M_PI, M_PI * 1.5);
    cairo_close_path(cr);
}
} // namespace

decoration_theme_t::decoration_theme_t()
{}

int decoration_theme_t::get_title_height() const
{
    return title_height;
}

int decoration_theme_t::get_border_size() const
{
    return border_size;
}

void decoration_theme_t::set_buttons(button_type_t flags)
{
    button_flags = flags;
}

wf::color_t decoration_theme_t::get_active_color() const
{
    return active_color;
}

wf::color_t decoration_theme_t::get_inactive_color() const
{
    return inactive_color;
}

wf::color_t decoration_theme_t::get_font_color() const
{
    return font_color;
}

bool decoration_theme_t::is_light_surface(bool active) const
{
    wf::color_t base = active ? (wf::color_t)active_color : (wf::color_t)inactive_color;
    const double luma = 0.2126 * base.r + 0.7152 * base.g + 0.0722 * base.b;
    return luma > 0.55;
}

void decoration_theme_t::set_color_changed_callback(std::function<void()> cb)
{
    active_color.set_callback(cb);
    inactive_color.set_callback(cb);
    font_color.set_callback(cb);
}

cairo_surface_t *decoration_theme_t::render_titlebar(int width, int height,
    double scale, bool active, bool rounded) const
{
    const int px_w = std::max(1, static_cast<int>(std::ceil(width * scale)));
    const int px_h = std::max(1, static_cast<int>(std::ceil(height * scale)));
    auto surface   = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, px_w, px_h);

    if ((width <= 0) || (height <= 0))
    {
        return surface;
    }

    auto cr = cairo_create(surface);
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_BEST);

    // Clear transparent so rounded corners are genuinely anti-aliased alpha
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
    cairo_paint(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);
    cairo_scale(cr, scale, scale);

    const double w = static_cast<double>(width);
    const double h = static_cast<double>(height);
    const double r = rounded ? std::min(12.0, std::min(w * 0.5, h * 0.85)) : 0.0;

    wf::color_t base = active ? (wf::color_t)active_color : (wf::color_t)inactive_color;
    const double alpha  = clamp01(base.a);
    const bool is_light = is_light_surface(active);
    const double lift   = is_light ? (active ? 0.025 : 0.012) : (active ? 0.036 : 0.016);

    // 1. Material Glass vertical depth gradient
    add_top_rounded_rect_path(cr, 0.0, 0.0, w, h, r);
    cairo_pattern_t *grad = cairo_pattern_create_linear(0.0, 0.0, 0.0, h);
    cairo_pattern_add_color_stop_rgba(grad, 0.0,
        clamp01(base.r + lift), clamp01(base.g + lift), clamp01(base.b + lift * 1.15), alpha);
    cairo_pattern_add_color_stop_rgba(grad, 1.0,
        clamp01(base.r), clamp01(base.g), clamp01(base.b), alpha);
    cairo_set_source(cr, grad);
    cairo_fill(cr);
    cairo_pattern_destroy(grad);

    // 2. Subtle top specular glass sheen (brighter across center, fading toward corners)
    cairo_save(cr);
    add_top_rounded_rect_path(cr, 0.0, 0.0, w, h, r);
    cairo_clip(cr);

    cairo_pattern_t *spec = cairo_pattern_create_linear(0.0, 0.0, w, 0.0);
    const double spec_peak = is_light ? (active ? 0.55 : 0.25) : (active ? 0.17 : 0.06);
    const double spec_side = is_light ? (active ? 0.22 : 0.10) : (active ? 0.07 : 0.025);
    cairo_pattern_add_color_stop_rgba(spec, 0.0, 1.0, 1.0, 1.0, spec_side);
    cairo_pattern_add_color_stop_rgba(spec, 0.25, 1.0, 1.0, 1.0, spec_peak);
    cairo_pattern_add_color_stop_rgba(spec, 0.50, 1.0, 1.0, 1.0, spec_peak * 1.15);
    cairo_pattern_add_color_stop_rgba(spec, 0.75, 1.0, 1.0, 1.0, spec_peak);
    cairo_pattern_add_color_stop_rgba(spec, 1.0, 1.0, 1.0, 1.0, spec_side);

    cairo_set_source(cr, spec);
    cairo_set_line_width(cr, 1.0);
    add_top_rounded_rect_path(cr, 0.5, 0.5, w - 1.0, h + 1.0, std::max(0.0, r - 0.5));
    cairo_stroke(cr);
    cairo_pattern_destroy(spec);

    // 3. Crisp 1px bottom hairline separating header from window content
    if (is_light)
    {
        cairo_set_source_rgba(cr, 0.0, 0.0, 0.0, active ? 0.12 : 0.07);
    } else
    {
        cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, active ? 0.08 : 0.04);
    }
    cairo_set_line_width(cr, 1.0);
    cairo_move_to(cr, 0.0, h - 0.5);
    cairo_line_to(cr, w, h - 0.5);
    cairo_stroke(cr);

    cairo_restore(cr);

    cairo_surface_flush(surface);
    cairo_destroy(cr);
    return surface;
}

void decoration_theme_t::render_borders(const wf::scene::render_instruction_t& data,
    wf::geometry_t frame_rect, int titlebar_height, int border_thickness, bool active) const
{
    if (border_thickness <= 0)
    {
        return;
    }

    wf::color_t base = active ? (wf::color_t)active_color : (wf::color_t)inactive_color;
    // Translucent glass edge strip that flows cleanly from the Liquid Glass header
    base.a = static_cast<float>(std::min(static_cast<double>(base.a), active ? 0.62 : 0.46));
    const bool is_light = is_light_surface(active);
    const double rim_target = is_light ? 0.0 : 1.0;
    const double rim_a = is_light ? (active ? 0.18 : 0.09) : (active ? 0.22 : 0.08);
    // Blend subtle glass rim color on top of base for the outer 1px edge
    wf::color_t rim{
        static_cast<float>(lerp(base.r, rim_target, rim_a)),
        static_cast<float>(lerp(base.g, rim_target, rim_a)),
        static_cast<float>(lerp(base.b, rim_target, rim_a)),
        static_cast<float>(std::min(1.0, static_cast<double>(base.a) + 0.14))
    };

    const int body_y = frame_rect.y + titlebar_height;
    const int body_h = std::max(0, frame_rect.height - titlebar_height);

    // Left strip
    wlr_box left_box{frame_rect.x, body_y, border_thickness, body_h};
    data.pass->add_rect(base, data.target, left_box, data.damage);
    wlr_box left_rim{frame_rect.x, body_y, 1, body_h};
    data.pass->add_rect(rim, data.target, left_rim, data.damage);

    // Right strip
    wlr_box right_box{frame_rect.x + frame_rect.width - border_thickness, body_y, border_thickness, body_h};
    data.pass->add_rect(base, data.target, right_box, data.damage);
    wlr_box right_rim{frame_rect.x + frame_rect.width - 1, body_y, 1, body_h};
    data.pass->add_rect(rim, data.target, right_rim, data.damage);

    // Bottom strip
    wlr_box bot_box{frame_rect.x, frame_rect.y + frame_rect.height - border_thickness, frame_rect.width, border_thickness};
    data.pass->add_rect(base, data.target, bot_box, data.damage);
    wlr_box bot_rim{frame_rect.x, frame_rect.y + frame_rect.height - 1, frame_rect.width, 1};
    data.pass->add_rect(rim, data.target, bot_rim, data.damage);
}

cairo_surface_t *decoration_theme_t::render_text(const std::string& text,
    int width, int height, double scale, bool active, int right_reserve) const
{
    const int px_w = std::max(1, static_cast<int>(std::ceil(width * scale)));
    const int px_h = std::max(1, static_cast<int>(std::ceil(height * scale)));
    auto surface   = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, px_w, px_h);

    if ((width <= 4) || (height <= 4) || text.empty())
    {
        return surface;
    }

    auto cr = cairo_create(surface);
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_BEST);
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
    cairo_paint(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);
    cairo_scale(cr, scale, scale);

    // Modern GNOME Adwaita / macOS title typography (~12.5px SemiBold)
    const double font_size = std::max(11.0, std::min(13.5, height * 0.37));

    PangoFontDescription *font_desc = pango_font_description_from_string(((std::string)font).c_str());
    pango_font_description_set_weight(font_desc, PANGO_WEIGHT_SEMIBOLD);
    pango_font_description_set_absolute_size(font_desc, font_size * PANGO_SCALE);

    PangoLayout *layout = pango_cairo_create_layout(cr);
    pango_layout_set_font_description(layout, font_desc);
    pango_layout_set_single_paragraph_mode(layout, TRUE);
    pango_layout_set_ellipsize(layout, PANGO_ELLIPSIZE_END);
    pango_layout_set_text(layout, text.c_str(), static_cast<int>(text.size()));

    const int left_pad  = 14;
    const int safe_r    = std::max(left_pad, right_reserve + 10);
    const int sym_avail = width - 2 * safe_r;

    int box_x = left_pad;
    int box_w = std::max(0, width - left_pad - safe_r);

    if (sym_avail >= 120)
    {
        // True optical centering across the full titlebar
        box_x = safe_r;
        box_w = sym_avail;
        pango_layout_set_alignment(layout, PANGO_ALIGN_CENTER);
    } else
    {
        // Narrow window: clean left-padded fallback so title stays readable
        pango_layout_set_alignment(layout, PANGO_ALIGN_LEFT);
    }

    if (box_w > 8)
    {
        pango_layout_set_width(layout, box_w * PANGO_SCALE);

        int text_w = 0;
        int text_h = 0;
        pango_layout_get_pixel_size(layout, &text_w, &text_h);
        const double text_y = std::max(0.0, (height - text_h) * 0.5);

        wf::color_t color = font_color;
        const bool is_light = is_light_surface(active);
        const double text_alpha = color.a * (active ? 0.96 : 0.56);

        // Subtle optical contrast shadow so titles stay crisp over live refracted backdrops
        if (is_light)
        {
            cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, active ? 0.30 : 0.16);
        } else
        {
            cairo_set_source_rgba(cr, 0.0, 0.0, 0.0, active ? 0.32 : 0.18);
        }
        cairo_move_to(cr, box_x, text_y + 0.75);
        pango_cairo_show_layout(cr, layout);

        cairo_move_to(cr, box_x, text_y);
        cairo_set_source_rgba(cr, color.r, color.g, color.b, text_alpha);
        pango_cairo_show_layout(cr, layout);
    }

    pango_font_description_free(font_desc);
    g_object_unref(layout);
    cairo_surface_flush(surface);
    cairo_destroy(cr);

    return surface;
}

cairo_surface_t *decoration_theme_t::get_button_surface(button_type_t button,
    const button_state_t& state) const
{
    // 2x HiDPI supersampling for razor-sharp curves and icons on scaled displays
    constexpr double ss = 2.0;
    const int px_w = std::max(2, static_cast<int>(std::ceil(state.width * ss)));
    const int px_h = std::max(2, static_cast<int>(std::ceil(state.height * ss)));

    cairo_surface_t *button_surface = cairo_image_surface_create(
        CAIRO_FORMAT_ARGB32, px_w, px_h);

    auto cr = cairo_create(button_surface);
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_BEST);

    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
    cairo_paint(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);
    cairo_scale(cr, ss, ss);

    const double w  = state.width;
    const double h  = state.height;
    const double cx = w * 0.5;
    const double cy = h * 0.5;
    const double r  = std::min(w, h) * 0.5 - 0.5;

    const double hov    = clamp01(state.hover_progress);
    const double press  = clamp01(-state.hover_progress);
    const bool active   = state.active;
    const bool is_light = is_light_surface(active);
    const double base_ch = is_light ? 0.0 : 1.0;

    // Circular Material Glass pill background
    double bg_r = base_ch, bg_g = base_ch, bg_b = base_ch;
    double bg_a  = is_light ? (active ? 0.095 : 0.045) : (active ? 0.11 : 0.05);
    double rim_a = is_light ? (active ? 0.14 : 0.06) : (active ? 0.14 : 0.055);

    if (button == BUTTON_CLOSE)
    {
        if (hov > 0.001)
        {
            bg_r = lerp(base_ch, 0.89, hov);
            bg_g = lerp(base_ch, 0.30, hov);
            bg_b = lerp(base_ch, 0.36, hov);
            bg_a = lerp(bg_a, 0.90, hov);
            rim_a = lerp(rim_a, 0.24, hov);
        } else if (press > 0.001)
        {
            bg_r = 0.76;
            bg_g = 0.22;
            bg_b = 0.28;
            bg_a = 0.96;
            rim_a = 0.18;
        }
    } else
    {
        if (hov > 0.001)
        {
            bg_a  = lerp(bg_a, is_light ? 0.15 : 0.19, hov);
            rim_a = lerp(rim_a, is_light ? 0.18 : 0.20, hov);
        } else if (press > 0.001)
        {
            bg_a  = is_light ? 0.11 : 0.12;
            rim_a = is_light ? 0.14 : 0.14;
        }
    }

    // Fill pill
    cairo_set_source_rgba(cr, bg_r, bg_g, bg_b, bg_a);
    cairo_arc(cr, cx, cy, r, 0.0, 2.0 * M_PI);
    cairo_fill(cr);

    // Subtle glass rim
    cairo_set_line_width(cr, 0.75);
    cairo_set_source_rgba(cr, base_ch, base_ch, base_ch, rim_a);
    cairo_arc(cr, cx, cy, r - 0.35, 0.0, 2.0 * M_PI);
    cairo_stroke(cr);

    // Crisp anti-aliased symbolic icon
    double icon_a = active ? 0.86 : 0.44;
    if (hov > 0.001 || press > 0.001)
    {
        icon_a = lerp(icon_a, 1.0, std::max(hov, press));
    }

    wf::color_t fc = font_color;
    double ic_r = is_light ? fc.r : 0.96;
    double ic_g = is_light ? fc.g : 0.97;
    double ic_b = is_light ? fc.b : 0.99;
    if (button == BUTTON_CLOSE && (hov > 0.001 || press > 0.001))
    {
        const double red_t = std::max(hov, press);
        ic_r = lerp(ic_r, 0.98, red_t);
        ic_g = lerp(ic_g, 0.98, red_t);
        ic_b = lerp(ic_b, 0.99, red_t);
    }

    cairo_set_source_rgba(cr, ic_r, ic_g, ic_b, icon_a);
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);

    const double s = std::min(w, h);
    switch (button)
    {
      case BUTTON_CLOSE:
      {
          const double d = s * 0.175;
          cairo_set_line_width(cr, 1.45);
          cairo_move_to(cr, cx - d, cy - d);
          cairo_line_to(cr, cx + d, cy + d);
          cairo_move_to(cr, cx + d, cy - d);
          cairo_line_to(cr, cx - d, cy + d);
          cairo_stroke(cr);
          break;
      }

      case BUTTON_TOGGLE_MAXIMIZE:
      {
          const double box = s * 0.36;
          cairo_set_line_width(cr, 1.35);
          add_rounded_rect_path(cr, cx - box * 0.5, cy - box * 0.5, box, box, 1.5);
          cairo_stroke(cr);
          break;
      }

      case BUTTON_MINIMIZE:
      {
          const double half_w = s * 0.19;
          cairo_set_line_width(cr, 1.45);
          cairo_move_to(cr, cx - half_w, cy + 0.5);
          cairo_line_to(cr, cx + half_w, cy + 0.5);
          cairo_stroke(cr);
          break;
      }

      default:
        break;
    }

    cairo_surface_flush(button_surface);
    cairo_destroy(cr);

    return button_surface;
}
}
