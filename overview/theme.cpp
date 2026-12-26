#include "theme.hpp"
#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <sys/stat.h>

namespace mg_overview
{

namespace
{
void rounded_rect_path(cairo_t *cr, double x, double y, double w, double h, double r)
{
    r = std::min(r, std::min(w, h) * 0.5);
    const double pi = 3.14159265358979323846;
    cairo_new_sub_path(cr);
    cairo_arc(cr, x + w - r, y + r, r, -pi * 0.5, 0.0);
    cairo_arc(cr, x + w - r, y + h - r, r, 0.0, pi * 0.5);
    cairo_arc(cr, x + r, y + h - r, r, pi * 0.5, pi);
    cairo_arc(cr, x + r, y + r, r, pi, pi * 1.5);
    cairo_close_path(cr);
}

std::string extract_json_string(const std::string& src, const std::string& key, size_t start_pos = 0)
{
    std::string needle = "\"" + key + "\"";
    size_t pos = src.find(needle, start_pos);
    if (pos == std::string::npos)
    {
        return "";
    }
    pos = src.find(':', pos + needle.size());
    if (pos == std::string::npos)
    {
        return "";
    }
    size_t q1 = src.find('"', pos + 1);
    if (q1 == std::string::npos)
    {
        return "";
    }
    size_t q2 = src.find('"', q1 + 1);
    if (q2 == std::string::npos)
    {
        return "";
    }
    return src.substr(q1 + 1, q2 - q1 - 1);
}
} // namespace

overview_theme_t::overview_theme_t()
{
    const char *home = std::getenv("HOME");
    std::string home_str = home ? home : "/home/lordofthesticks";
    theme_path = home_str + "/.local/state/material-glass/theme.json";
    reload_if_changed();
}

bool overview_theme_t::parse_hex_color(const std::string& hex, glm::vec4& out)
{
    if (hex.size() != 7 || hex[0] != '#')
    {
        return false;
    }
    auto byte_at = [&](size_t idx) -> int {
        char buf[3] = {hex[idx], hex[idx + 1], '\0'};
        char *end = nullptr;
        long v = std::strtol(buf, &end, 16);
        if (!end || *end != '\0') return -1;
        return static_cast<int>(v);
    };
    int r = byte_at(1);
    int g = byte_at(3);
    int b = byte_at(5);
    if (r < 0 || g < 0 || b < 0)
    {
        return false;
    }
    out = glm::vec4(r / 255.0f, g / 255.0f, b / 255.0f, 1.0f);
    return true;
}

bool overview_theme_t::reload_if_changed()
{
    struct stat st{};
    if (stat(theme_path.c_str(), &st) != 0)
    {
        return false;
    }
    if (st.st_mtime == last_mtime)
    {
        return false;
    }
    last_mtime = st.st_mtime;

    std::ifstream in(theme_path);
    if (!in.is_open())
    {
        return false;
    }
    std::ostringstream ss;
    ss << in.rdbuf();
    std::string content = ss.str();

    palette_t next;
    std::string mode = extract_json_string(content, "mode");
    next.is_light = (mode == "light");

    size_t colors_pos = content.find("\"colors\"");
    if (colors_pos == std::string::npos)
    {
        colors_pos = 0;
    }

    auto load_col = [&](const char *k, glm::vec4& dst) {
        std::string v = extract_json_string(content, k, colors_pos);
        if (!v.empty())
        {
            parse_hex_color(v, dst);
        }
    };

    load_col("primary", next.primary);
    load_col("on_primary", next.on_primary);
    load_col("primary_container", next.primary_container);
    load_col("surface_container_lowest", next.surface_lowest);
    load_col("surface_container_low", next.surface_low);
    load_col("surface_container", next.surface_container);
    load_col("surface_container_high", next.surface_high);
    load_col("on_surface", next.on_surface);
    load_col("on_surface_variant", next.on_surface_variant);
    load_col("outline", next.outline);
    load_col("error", next.error);
    load_col("on_error", next.on_error);
    load_col("error_container", next.error_container);

    pal = next;
    return true;
}

wf::owned_texture_t overview_theme_t::render_pill_label(
    const std::string& text,
    int font_px,
    int max_logical_w,
    float scale,
    bool emphasized,
    int& out_logical_w,
    int& out_logical_h) const
{
    const float sc = std::max(1.0f, scale);
    const std::string display = text.empty() ? "Window" : text;

    // Measure text extents with Pango
    cairo_surface_t *tmp = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 1, 1);
    cairo_t *tcr = cairo_create(tmp);

    PangoLayout *layout = pango_cairo_create_layout(tcr);
    PangoFontDescription *desc = pango_font_description_from_string("Adwaita Sans");
    pango_font_description_set_weight(desc, emphasized ? PANGO_WEIGHT_SEMIBOLD : PANGO_WEIGHT_MEDIUM);
    pango_font_description_set_absolute_size(desc, font_px * PANGO_SCALE);
    pango_layout_set_font_description(layout, desc);
    pango_layout_set_single_paragraph_mode(layout, TRUE);
    pango_layout_set_ellipsize(layout, PANGO_ELLIPSIZE_END);

    const double pad_x = 12.0;
    const double pad_y = 5.0;
    const int avail_text_w = std::max(24, static_cast<int>(max_logical_w - pad_x * 2.0));
    pango_layout_set_width(layout, avail_text_w * PANGO_SCALE);
    pango_layout_set_text(layout, display.c_str(), static_cast<int>(display.size()));

    PangoRectangle ink{}, logical{};
    pango_layout_get_pixel_extents(layout, &ink, &logical);

    const int text_w = std::min(avail_text_w, std::max(1, logical.width));
    const int text_h = std::max(font_px, logical.height);
    out_logical_w = std::clamp(static_cast<int>(std::ceil(text_w + pad_x * 2.0)), 32, std::max(32, max_logical_w));
    out_logical_h = static_cast<int>(std::ceil(text_h + pad_y * 2.0));

    g_object_unref(layout);
    cairo_destroy(tcr);
    cairo_surface_destroy(tmp);

    const int px_w = std::max(1, static_cast<int>(std::ceil(out_logical_w * sc)));
    const int px_h = std::max(1, static_cast<int>(std::ceil(out_logical_h * sc)));

    cairo_surface_t *surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, px_w, px_h);
    cairo_t *cr = cairo_create(surface);
    cairo_scale(cr, sc, sc);

    // Frosted capsule background
    const double r = out_logical_h * 0.5;
    rounded_rect_path(cr, 0.5, 0.5, out_logical_w - 1.0, out_logical_h - 1.0, r);

    if (emphasized)
    {
        if (pal.is_light)
        {
            cairo_set_source_rgba(cr, pal.primary.r, pal.primary.g, pal.primary.b, 0.90);
        }
        else
        {
            cairo_set_source_rgba(cr,
                pal.surface_high.r * 0.65 + pal.primary.r * 0.35,
                pal.surface_high.g * 0.65 + pal.primary.g * 0.35,
                pal.surface_high.b * 0.65 + pal.primary.b * 0.35,
                0.88);
        }
    }
    else
    {
        if (pal.is_light)
        {
            cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.78);
        }
        else
        {
            cairo_set_source_rgba(cr, pal.surface_low.r, pal.surface_low.g, pal.surface_low.b, 0.80);
        }
    }
    cairo_fill_preserve(cr);

    // Subtle crisp glass border
    if (emphasized)
    {
        cairo_set_source_rgba(cr, pal.primary.r, pal.primary.g, pal.primary.b, 0.78);
    }
    else
    {
        auto b = pal.glass_border(0.22f);
        cairo_set_source_rgba(cr, b.r, b.g, b.b, b.a);
    }
    cairo_set_line_width(cr, 1.0);
    cairo_stroke(cr);

    // Render centered text
    PangoLayout *draw_layout = pango_cairo_create_layout(cr);
    pango_layout_set_font_description(draw_layout, desc);
    pango_layout_set_single_paragraph_mode(draw_layout, TRUE);
    pango_layout_set_ellipsize(draw_layout, PANGO_ELLIPSIZE_END);
    pango_layout_set_width(draw_layout, avail_text_w * PANGO_SCALE);
    pango_layout_set_text(draw_layout, display.c_str(), static_cast<int>(display.size()));

    PangoRectangle d_logical{};
    pango_layout_get_pixel_extents(draw_layout, nullptr, &d_logical);
    double tx = (out_logical_w - d_logical.width) * 0.5;
    double ty = (out_logical_h - d_logical.height) * 0.5;

    if (emphasized && pal.is_light)
    {
        cairo_set_source_rgba(cr, pal.on_primary.r, pal.on_primary.g, pal.on_primary.b, 0.98);
    }
    else
    {
        cairo_set_source_rgba(cr, pal.on_surface.r, pal.on_surface.g, pal.on_surface.b, emphasized ? 0.98 : 0.90);
    }
    cairo_move_to(cr, tx, ty);
    pango_cairo_show_layout(cr, draw_layout);

    g_object_unref(draw_layout);
    pango_font_description_free(desc);
    cairo_destroy(cr);
    cairo_surface_flush(surface);

    wf::owned_texture_t tex{surface};
    cairo_surface_destroy(surface);
    return tex;
}

wf::owned_texture_t overview_theme_t::render_close_button(
    int logical_diameter,
    float scale,
    bool hovered) const
{
    const float sc = std::max(1.0f, scale);
    const int d = std::max(20, logical_diameter);
    // Extra 4px pad around circle for crisp soft drop shadow
    const double pad = 4.0;
    const double total = d + pad * 2.0;
    const int px = static_cast<int>(std::ceil(total * sc));

    cairo_surface_t *surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, px, px);
    cairo_t *cr = cairo_create(surface);
    cairo_scale(cr, sc, sc);

    const double cx = total * 0.5;
    const double cy = total * 0.5;
    const double r = d * 0.5;
    const double pi = 3.14159265358979323846;

    // Subtle soft circular shadow
    cairo_pattern_t *sh = cairo_pattern_create_radial(cx, cy + 1.2, r * 0.45, cx, cy + 1.2, r + 3.2);
    cairo_pattern_add_color_stop_rgba(sh, 0.0, 0.0, 0.0, 0.0, hovered ? 0.46 : 0.34);
    cairo_pattern_add_color_stop_rgba(sh, 1.0, 0.0, 0.0, 0.0, 0.0);
    cairo_set_source(cr, sh);
    cairo_arc(cr, cx, cy + 1.2, r + 3.2, 0.0, pi * 2.0);
    cairo_fill(cr);
    cairo_pattern_destroy(sh);

    // Circular badge fill
    cairo_arc(cr, cx, cy, r - 0.5, 0.0, pi * 2.0);
    if (hovered)
    {
        if (pal.is_light)
        {
            cairo_set_source_rgba(cr, pal.error.r, pal.error.g, pal.error.b, 0.96);
        }
        else
        {
            cairo_set_source_rgba(cr, 0.89, 0.27, 0.30, 0.96);
        }
    }
    else
    {
        if (pal.is_light)
        {
            cairo_set_source_rgba(cr, 0.97, 0.97, 0.99, 0.90);
        }
        else
        {
            cairo_set_source_rgba(cr, pal.surface_high.r, pal.surface_high.g, pal.surface_high.b, 0.90);
        }
    }
    cairo_fill_preserve(cr);

    // Crisp rim
    if (hovered)
    {
        cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.35);
    }
    else
    {
        auto b = pal.glass_border(0.32f);
        cairo_set_source_rgba(cr, b.r, b.g, b.b, b.a);
    }
    cairo_set_line_width(cr, 1.0);
    cairo_stroke(cr);

    // Crisp rounded 'x' glyph
    const double arm = r * 0.38;
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_width(cr, 2.0);
    if (hovered)
    {
        cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.98);
    }
    else
    {
        cairo_set_source_rgba(cr, pal.on_surface.r, pal.on_surface.g, pal.on_surface.b, 0.90);
    }
    cairo_move_to(cr, cx - arm, cy - arm);
    cairo_line_to(cr, cx + arm, cy + arm);
    cairo_move_to(cr, cx + arm, cy - arm);
    cairo_line_to(cr, cx - arm, cy + arm);
    cairo_stroke(cr);

    cairo_destroy(cr);
    cairo_surface_flush(surface);

    wf::owned_texture_t tex{surface};
    cairo_surface_destroy(surface);
    return tex;
}

wf::owned_texture_t overview_theme_t::render_plus_icon(
    int logical_size,
    float scale,
    bool highlighted) const
{
    const float sc = std::max(1.0f, scale);
    const int s = std::max(20, logical_size);
    const int px = static_cast<int>(std::ceil(s * sc));

    cairo_surface_t *surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, px, px);
    cairo_t *cr = cairo_create(surface);
    cairo_scale(cr, sc, sc);

    const double cx = s * 0.5;
    const double cy = s * 0.5;
    const double arm = s * 0.28;

    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_width(cr, 2.4);
    if (highlighted)
    {
        cairo_set_source_rgba(cr, pal.primary.r, pal.primary.g, pal.primary.b, 0.98);
    }
    else
    {
        cairo_set_source_rgba(cr, pal.on_surface.r, pal.on_surface.g, pal.on_surface.b, 0.72);
    }

    cairo_move_to(cr, cx - arm, cy);
    cairo_line_to(cr, cx + arm, cy);
    cairo_move_to(cr, cx, cy - arm);
    cairo_line_to(cr, cx, cy + arm);
    cairo_stroke(cr);

    cairo_destroy(cr);
    cairo_surface_flush(surface);

    wf::owned_texture_t tex{surface};
    cairo_surface_destroy(surface);
    return tex;
}

} // namespace mg_overview
