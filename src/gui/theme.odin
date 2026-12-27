package main

// 1:1 keybr.com theme palettes & responsive rem scaling.
// Every hex value is exact LESS output from keybr-themes/lib/themes/*.less.
// Every sRGB color is converted to linear RGBA via sati.color_from_srgb.

import kcol "keybr:color"
import sati "sati:."

Color_Theme_Id :: enum {
	System,
	Light,
	Dark,
	Gray,
	Yellow,
	Garden,
	Coffee,
	Chocolate,
	Honey,
}

COLOR_THEME_NAMES := [Color_Theme_Id]string {
	.System    = "System",
	.Light     = "Light",
	.Dark      = "Dark",
	.Gray      = "Gray",
	.Yellow    = "Yellow",
	.Garden    = "Garden",
	.Coffee    = "Coffee",
	.Chocolate = "Chocolate",
	.Honey     = "Honey",
}

// Exact FONTS list from packages/keybr-themes/lib/themes/themes.ts.
Font_Theme_Id :: enum {
	Open_Sans,
	Roboto,
	Rubik,
	Shantell_Sans,
	Spectral,
	Nunito,
	Ubuntu,
	Cormorant,
	Sans_Serif,
	Serif,
	Monospace,
	Cursive,
}

FONT_THEME_NAMES := [Font_Theme_Id]string {
	.Open_Sans     = "Open Sans",
	.Roboto        = "Roboto",
	.Rubik         = "Rubik",
	.Shantell_Sans = "Shantell Sans",
	.Spectral      = "Spectral",
	.Nunito        = "Nunito",
	.Ubuntu        = "Ubuntu",
	.Cormorant     = "Cormorant",
	.Sans_Serif    = "sans-serif",
	.Serif         = "serif",
	.Monospace     = "monospace",
	.Cursive       = "cursive",
}

Page_Id :: enum {
	Practice,
	Settings,
	Profile,
	Help,
	Typing_Test,
	Layouts,
	Account,
}

Practice_View_Mode :: enum {
	Normal,
	Compact,
	Bare,
}

Palette :: struct {
	// Primary & Secondary ramps
	primary_d2:         sati.RGBA,
	primary_d1:         sati.RGBA,
	primary:            sati.RGBA,
	primary_l1:         sati.RGBA,
	primary_l2:         sati.RGBA,

	secondary_d1:       sati.RGBA,
	secondary:          sati.RGBA,
	secondary_l1:       sati.RGBA,
	secondary_l2:       sati.RGBA,
	secondary_f1:       sati.RGBA,
	secondary_f2:       sati.RGBA,

	accent_d2:          sati.RGBA,
	accent_d1:          sati.RGBA,
	accent:             sati.RGBA,
	accent_l1:          sati.RGBA,
	accent_l2:          sati.RGBA,

	error:              sati.RGBA,
	shadow:             sati.RGBA,

	// Semantic tokens from theme.less + palettes.less
	bg:                 sati.RGBA,
	text:               sati.RGBA,
	text_f1:            sati.RGBA,
	text_f2:            sati.RGBA,
	separator:          sati.RGBA,

	textinput:          sati.RGBA,
	textinput_special:  sati.RGBA,
	textinput_hit:      sati.RGBA,
	textinput_miss:     sati.RGBA,
	cursor_fg:          sati.RGBA,
	cursor_bg:          sati.RGBA,

	name_color:         sati.RGBA,
	value_color:        sati.RGBA,
	value_more:         sati.RGBA,
	value_less:         sati.RGBA,

	slow_key_srgb:      kcol.Rgb,
	fast_key_srgb:      kcol.Rgb,
	effort:             sati.RGBA,

	kb_frame:           sati.RGBA,
	kb_button:          sati.RGBA,
	kb_button_down:     sati.RGBA,
	kb_symbol:          sati.RGBA,
	kb_symbol_down:     sati.RGBA,
	kb_dead:            sati.RGBA,
	kb_ligature:        sati.RGBA,
	kb_pointer:         sati.RGBA,

	zone_pinky:         sati.RGBA,
	zone_ring:          sati.RGBA,
	zone_middle:        sati.RGBA,
	zone_left_index:    sati.RGBA,
	zone_right_index:   sati.RGBA,
	zone_thumb:         sati.RGBA,

	chart_frame:        sati.RGBA,
	chart_speed:        sati.RGBA,
	chart_accuracy:     sati.RGBA,
	chart_complexity:   sati.RGBA,
	chart_threshold:    sati.RGBA,
	chart_hist_h:       sati.RGBA,
	chart_hist_m:       sati.RGBA,
	chart_hist_r:       sati.RGBA,

	daily_goal_bar:     sati.RGBA,
	daily_goal_frame:   sati.RGBA,

	button_fg:          sati.RGBA,
	button_bg:          sati.RGBA,
	button_focus_bg:    sati.RGBA,

	menu_fg:            sati.RGBA,
	menu_bg:            sati.RGBA,
	menu_hover_bg:      sati.RGBA,
	menu_selected_bg:   sati.RGBA,

	popup_fg:           sati.RGBA,
	popup_bg:           sati.RGBA,
}

// Responsive root rem from keybr-themes/lib/fonts/index.less.
rem_for_width :: proc(viewport_w: f32) -> f32 {
	if viewport_w >= 3840 do return 24
	if viewport_w >= 2560 do return 18
	if viewport_w >= 1920 do return 15
	if viewport_w >= 1600 do return 12
	if viewport_w >= 1440 do return 11
	if viewport_w >= 1280 do return 10
	return 8
}

srgb_hex :: proc(hex: u32, alpha: f32 = 1.0) -> sati.RGBA {
	r := f32((hex >> 16) & 0xFF) / 255.0
	g := f32((hex >> 8) & 0xFF) / 255.0
	b := f32(hex & 0xFF) / 255.0
	return sati.color_from_srgb({r, g, b, alpha})
}

srgb_rgb :: proc(hex: u32) -> kcol.Rgb {
	return kcol.Rgb{
		f64((hex >> 16) & 0xFF) / 255.0,
		f64((hex >> 8) & 0xFF) / 255.0,
		f64(hex & 0xFF) / 255.0,
		1.0,
	}
}

with_alpha :: proc(c: sati.RGBA, a: f32) -> sati.RGBA {
	return {c.r, c.g, c.b, a}
}

confidence_color :: proc(p: Palette, conf: f64) -> sati.RGBA {
	mixed := kcol.mix_colors(p.slow_key_srgb, p.fast_key_srgb, clamp(conf, 0, 1))
	return sati.color_from_srgb({f32(mixed.r), f32(mixed.g), f32(mixed.b), 1.0})
}

make_palette :: proc(mode: Color_Theme_Id) -> Palette {
	resolved := mode
	if resolved == .System {
		metrics := sati.get_platform_metrics()
		resolved = metrics.system_theme == .Dark ? .Dark : .Light
	}

	p: Palette
	#partial switch resolved {
	case .Light:
		p.primary_d2 = srgb_hex(0xded3d3)
		p.primary_d1 = srgb_hex(0xe9e1e1)
		p.primary    = srgb_hex(0xf4f0f0)
		p.primary_l1 = srgb_hex(0xfaf9f9)
		p.primary_l2 = srgb_hex(0xffffff)

		p.secondary_d1 = srgb_hex(0x141320)
		p.secondary    = srgb_hex(0x282640)
		p.secondary_l1 = srgb_hex(0x3c3960)
		p.secondary_l2 = srgb_hex(0x504c80)
		p.secondary_f1 = srgb_hex(0x514e63)
		p.secondary_f2 = srgb_hex(0x7a7786)

		p.accent_d2 = srgb_hex(0x14181f)
		p.accent_d1 = srgb_hex(0x292f3d)
		p.accent    = srgb_hex(0x3d475c)
		p.accent_l1 = srgb_hex(0x515f7b)
		p.accent_l2 = srgb_hex(0x667699)

		p.error  = srgb_hex(0xff3333)
		p.shadow = srgb_hex(0x000000, f32(0x44) / 255.0)

		p.textinput_special = srgb_hex(0x8e8b98)
		p.textinput_hit     = srgb_hex(0x7a7786)
		p.name_color        = srgb_hex(0x504c80)
		p.value_color       = srgb_hex(0x141320)

		p.slow_key_srgb = srgb_rgb(0xcc0000)
		p.fast_key_srgb = srgb_rgb(0x60d788)
		p.effort        = srgb_hex(0x6699ff)

		p.chart_speed      = srgb_hex(0x6fb48c)
		p.chart_accuracy   = srgb_hex(0xef522f)
		p.chart_complexity = srgb_hex(0xac71d0)
		p.chart_threshold  = srgb_hex(0xd2649a)
		p.chart_hist_h     = srgb_hex(0x5f6cb4)
		p.chart_hist_m     = srgb_hex(0xb43f3e)
		p.chart_hist_r     = srgb_hex(0xb140b4)

		p.zone_pinky       = srgb_hex(0x8ec07c)
		p.zone_ring        = srgb_hex(0xb8bb26)
		p.zone_middle      = srgb_hex(0xfabd2f)
		p.zone_left_index  = srgb_hex(0x83a698)
		p.zone_right_index = srgb_hex(0xd3869b)
		p.zone_thumb       = srgb_hex(0xd66354)

	case .Dark:
		p.primary_d2 = srgb_hex(0x4d4d4d)
		p.primary_d1 = srgb_hex(0x404040)
		p.primary    = srgb_hex(0x333333)
		p.primary_l1 = srgb_hex(0x2e2e2e)
		p.primary_l2 = srgb_hex(0x2b2b2b)

		p.secondary_d1 = srgb_hex(0xb8b3b3)
		p.secondary    = srgb_hex(0x9f9999)
		p.secondary_l1 = srgb_hex(0x867f7f)
		p.secondary_l2 = srgb_hex(0x6c6666)
		p.secondary_f1 = srgb_hex(0x898585)
		p.secondary_f2 = srgb_hex(0x747070)

		p.accent_d2 = srgb_hex(0x524d4d)
		p.accent_d1 = srgb_hex(0x5f5a5a)
		p.accent    = srgb_hex(0x6c6666)
		p.accent_l1 = srgb_hex(0x797272)
		p.accent_l2 = srgb_hex(0x867f7f)

		p.error  = srgb_hex(0x9b4545)
		p.shadow = srgb_hex(0x000000, f32(0x88) / 255.0)

		p.textinput_special = srgb_hex(0x696666)
		p.textinput_hit     = srgb_hex(0x747070)
		p.name_color        = srgb_hex(0xd0cece)
		p.value_color       = srgb_hex(0x867f7f)

		p.slow_key_srgb = srgb_rgb(0x8c1818)
		p.fast_key_srgb = srgb_rgb(0x448154)
		p.effort        = srgb_hex(0x2d4a86)

		p.chart_speed      = srgb_hex(0x517460)
		p.chart_accuracy   = srgb_hex(0x914231)
		p.chart_complexity = srgb_hex(0x705282)
		p.chart_threshold  = srgb_hex(0x824c66)
		p.chart_hist_h     = srgb_hex(0x495074)
		p.chart_hist_m     = srgb_hex(0x743938)
		p.chart_hist_r     = srgb_hex(0x723a74)

		p.zone_pinky       = srgb_hex(0x607a58)
		p.zone_ring        = srgb_hex(0x76772c)
		p.zone_middle      = srgb_hex(0x967831)
		p.zone_left_index  = srgb_hex(0x5b6c66)
		p.zone_right_index = srgb_hex(0x835c67)
		p.zone_thumb       = srgb_hex(0x844b44)

	case .Gray:
		p.primary_d2 = srgb_hex(0x9a9a9a)
		p.primary_d1 = srgb_hex(0xa6a6a6)
		p.primary    = srgb_hex(0xb3b3b3)
		p.primary_l1 = srgb_hex(0xc0c0c0)
		p.primary_l2 = srgb_hex(0xcccccc)

		p.secondary_d1 = srgb_hex(0x0c0c0c)
		p.secondary    = srgb_hex(0x262626)
		p.secondary_l1 = srgb_hex(0x404040)
		p.secondary_l2 = srgb_hex(0x595959)
		p.secondary_f1 = srgb_hex(0x424242)
		p.secondary_f2 = srgb_hex(0x5e5e5e)

		p.accent_d2 = srgb_hex(0x1a1a1a)
		p.accent_d1 = srgb_hex(0x333333)
		p.accent    = srgb_hex(0x4d4d4d)
		p.accent_l1 = srgb_hex(0x666666)
		p.accent_l2 = srgb_hex(0x808080)

		p.error  = srgb_hex(0xa34729)
		p.shadow = srgb_hex(0x000000, f32(0x44) / 255.0)

		p.textinput_special = srgb_hex(0x6c6c6c)
		p.textinput_hit     = srgb_hex(0x5e5e5e)
		p.name_color        = srgb_hex(0x595959)
		p.value_color       = srgb_hex(0x0c0c0c)

		p.slow_key_srgb = srgb_rgb(0xcf5f5f)
		p.fast_key_srgb = srgb_rgb(0x6fa882)
		p.effort        = srgb_hex(0x759ef0)

		p.chart_speed      = srgb_hex(0x7db494)
		p.chart_accuracy   = srgb_hex(0xe36549)
		p.chart_complexity = srgb_hex(0xad7eca)
		p.chart_threshold  = srgb_hex(0xcc749f)
		p.chart_hist_h     = srgb_hex(0x707ab4)
		p.chart_hist_m     = srgb_hex(0xb45655)
		p.chart_hist_r     = srgb_hex(0xb157b4)

		p.zone_pinky       = srgb_hex(0x95bd87)
		p.zone_ring        = srgb_hex(0xb7b942)
		p.zone_middle      = srgb_hex(0xecbb49)
		p.zone_left_index  = srgb_hex(0x8da99d)
		p.zone_right_index = srgb_hex(0xcd8fa0)
		p.zone_thumb       = srgb_hex(0xcf7367)

	case .Yellow:
		p.primary_d2 = srgb_hex(0xffd500)
		p.primary_d1 = srgb_hex(0xffde33)
		p.primary    = srgb_hex(0xffe666)
		p.primary_l1 = srgb_hex(0xffea80)
		p.primary_l2 = srgb_hex(0xffee99)

		p.secondary_d1 = srgb_hex(0x000000)
		p.secondary    = srgb_hex(0x26220d)
		p.secondary_l1 = srgb_hex(0x4c441a)
		p.secondary_l2 = srgb_hex(0x726627)
		p.secondary_f1 = srgb_hex(0x51491f)
		p.secondary_f2 = srgb_hex(0x7d7031)

		p.accent_d2 = srgb_hex(0x26220d)
		p.accent_d1 = srgb_hex(0x4d4419)
		p.accent    = srgb_hex(0x736626)
		p.accent_l1 = srgb_hex(0x998833)
		p.accent_l2 = srgb_hex(0xc0aa3f)

		p.error  = srgb_hex(0xb83d14)
		p.shadow = srgb_hex(0x000000, f32(0x44) / 255.0)

		p.textinput_special = srgb_hex(0x92843a)
		p.textinput_hit     = srgb_hex(0x7d7031)
		p.name_color        = srgb_hex(0x726627)
		p.value_color       = srgb_hex(0x000000)

		p.slow_key_srgb = srgb_rgb(0xcc8b00)
		p.fast_key_srgb = srgb_rgb(0x96d760)
		p.effort        = srgb_hex(0x956eff)

		p.chart_speed      = srgb_hex(0x9ac381)
		p.chart_accuracy   = srgb_hex(0xf47e40)
		p.chart_complexity = srgb_hex(0xc594b0)
		p.chart_threshold  = srgb_hex(0xe08b8a)
		p.chart_hist_h     = srgb_hex(0x8f919d)
		p.chart_hist_m     = srgb_hex(0xca714a)
		p.chart_hist_r     = srgb_hex(0xc8729d)

		p.zone_pinky       = srgb_hex(0xb0cb75)
		p.zone_ring        = srgb_hex(0xcdc839)
		p.zone_middle      = srgb_hex(0xfcc940)
		p.zone_left_index  = srgb_hex(0xa8b989)
		p.zone_right_index = srgb_hex(0xe0a38b)
		p.zone_thumb       = srgb_hex(0xe28a59)

	case .Garden:
		p.primary_d2 = srgb_hex(0xbad37e)
		p.primary_d1 = srgb_hex(0xc4da91)
		p.primary    = srgb_hex(0xcee0a4)
		p.primary_l1 = srgb_hex(0xd4e4af)
		p.primary_l2 = srgb_hex(0xd8e6b7)

		p.secondary_d1 = srgb_hex(0x1d271d)
		p.secondary    = srgb_hex(0x334532)
		p.secondary_l1 = srgb_hex(0x496347)
		p.secondary_l2 = srgb_hex(0x5f805d)
		p.secondary_f1 = srgb_hex(0x526449)
		p.secondary_f2 = srgb_hex(0x718360)

		p.accent_d2 = srgb_hex(0x1a2517)
		p.accent_d1 = srgb_hex(0x2f442b)
		p.accent    = srgb_hex(0x45633f)
		p.accent_l1 = srgb_hex(0x5b8253)
		p.accent_l2 = srgb_hex(0x729f69)

		p.error  = srgb_hex(0xe49874)
		p.shadow = srgb_hex(0x000000, f32(0x44) / 255.0)

		p.textinput_special = srgb_hex(0x80926b)
		p.textinput_hit     = srgb_hex(0x718360)
		p.name_color        = srgb_hex(0x5f805d)
		p.value_color       = srgb_hex(0x1d271d)

		p.slow_key_srgb = srgb_rgb(0xcc0000)
		p.fast_key_srgb = srgb_rgb(0x60d788)
		p.effort        = srgb_hex(0x6699ff)

		p.chart_speed      = srgb_hex(0x6fb48c)
		p.chart_accuracy   = srgb_hex(0xef522f)
		p.chart_complexity = srgb_hex(0xac71d0)
		p.chart_threshold  = srgb_hex(0xd2649a)
		p.chart_hist_h     = srgb_hex(0x5f6cb4)
		p.chart_hist_m     = srgb_hex(0xb43f3e)
		p.chart_hist_r     = srgb_hex(0xb140b4)

		p.zone_pinky       = srgb_hex(0x8ec07c)
		p.zone_ring        = srgb_hex(0xb8bb26)
		p.zone_middle      = srgb_hex(0xfabd2f)
		p.zone_left_index  = srgb_hex(0x83a698)
		p.zone_right_index = srgb_hex(0xd3869b)
		p.zone_thumb       = srgb_hex(0xd66354)

	case .Coffee:
		p.primary_d2 = srgb_hex(0xf4d6aa)
		p.primary_d1 = srgb_hex(0xf7e1c0)
		p.primary    = srgb_hex(0xfaecd7)
		p.primary_l1 = srgb_hex(0xfdf7ee)
		p.primary_l2 = srgb_hex(0xffffff)

		p.secondary_d1 = srgb_hex(0x0c0c0c)
		p.secondary    = srgb_hex(0x262626)
		p.secondary_l1 = srgb_hex(0x404040)
		p.secondary_l2 = srgb_hex(0x595959)
		p.secondary_f1 = srgb_hex(0x504e49)
		p.secondary_f2 = srgb_hex(0x7b756d)

		p.accent_d2 = srgb_hex(0x1a1a1a)
		p.accent_d1 = srgb_hex(0x333333)
		p.accent    = srgb_hex(0x4d4d4d)
		p.accent_l1 = srgb_hex(0x666666)
		p.accent_l2 = srgb_hex(0x808080)

		p.error  = srgb_hex(0xa34729)
		p.shadow = srgb_hex(0x000000, f32(0x44) / 255.0)

		p.textinput_special = srgb_hex(0x90897e)
		p.textinput_hit     = srgb_hex(0x7b756d)
		p.name_color        = srgb_hex(0x595959)
		p.value_color       = srgb_hex(0x0c0c0c)

		p.slow_key_srgb = srgb_rgb(0xcf5f5f)
		p.fast_key_srgb = srgb_rgb(0x6fa882)
		p.effort        = srgb_hex(0x759ef0)

		p.chart_speed      = srgb_hex(0x8bbf9b)
		p.chart_accuracy   = srgb_hex(0xf17151)
		p.chart_complexity = srgb_hex(0xbc8ad1)
		p.chart_threshold  = srgb_hex(0xda7fa6)
		p.chart_hist_h     = srgb_hex(0x7e86bb)
		p.chart_hist_m     = srgb_hex(0xc2625d)
		p.chart_hist_r     = srgb_hex(0xc062bb)

		p.zone_pinky       = srgb_hex(0xa4c98e)
		p.zone_ring        = srgb_hex(0xc5c549)
		p.zone_middle      = srgb_hex(0xfac651)
		p.zone_left_index  = srgb_hex(0x9bb4a5)
		p.zone_right_index = srgb_hex(0xdb9aa7)
		p.zone_thumb       = srgb_hex(0xdd7e6e)

	case .Chocolate:
		p.primary_d2 = srgb_hex(0x42332e)
		p.primary_d1 = srgb_hex(0x513e39)
		p.primary    = srgb_hex(0x604a43)
		p.primary_l1 = srgb_hex(0x6f564d)
		p.primary_l2 = srgb_hex(0x7e6158)

		p.secondary_d1 = srgb_hex(0xb6b6b6)
		p.secondary    = srgb_hex(0xcfcfcf)
		p.secondary_l1 = srgb_hex(0xe8e8e8)
		p.secondary_l2 = srgb_hex(0xffffff)
		p.secondary_f1 = srgb_hex(0xb9b4b3)
		p.secondary_f2 = srgb_hex(0xa39a97)

		p.accent_d2 = srgb_hex(0xce5f3f)
		p.accent_d1 = srgb_hex(0xd98167)
		p.accent    = srgb_hex(0xe3a390)
		p.accent_l1 = srgb_hex(0xedc5b9)
		p.accent_l2 = srgb_hex(0xf8e7e1)

		p.error  = srgb_hex(0xa34729)
		p.shadow = srgb_hex(0x000000, f32(0x44) / 255.0)

		p.textinput_special = srgb_hex(0x988c89)
		p.textinput_hit     = srgb_hex(0xa39a97)
		p.name_color        = srgb_hex(0xffffff)
		p.value_color       = srgb_hex(0xb6b6b6)

		p.slow_key_srgb = srgb_rgb(0xcf5f5f)
		p.fast_key_srgb = srgb_rgb(0x6fa882)
		p.effort        = srgb_hex(0x759ef0)

		p.chart_speed      = srgb_hex(0x6c9f7d)
		p.chart_accuracy   = srgb_hex(0xd25033)
		p.chart_complexity = srgb_hex(0x9d69b4)
		p.chart_threshold  = srgb_hex(0xbb5f89)
		p.chart_hist_h     = srgb_hex(0x5f659d)
		p.chart_hist_m     = srgb_hex(0xa3413f)
		p.chart_hist_r     = srgb_hex(0xa1429d)

		p.zone_pinky       = srgb_hex(0x85a871)
		p.zone_ring        = srgb_hex(0xa6a42c)
		p.zone_middle      = srgb_hex(0xdba633)
		p.zone_left_index  = srgb_hex(0x7c9487)
		p.zone_right_index = srgb_hex(0xbc7a89)
		p.zone_thumb       = srgb_hex(0xbe5e51)

	case .Honey:
		p.primary_d2 = srgb_hex(0xe6ac00)
		p.primary_d1 = srgb_hex(0xf0b400)
		p.primary    = srgb_hex(0xffbf00)
		p.primary_l1 = srgb_hex(0xffc51a)
		p.primary_l2 = srgb_hex(0xffcc33)

		p.secondary_d1 = srgb_hex(0x130b03)
		p.secondary    = srgb_hex(0x402609)
		p.secondary_l1 = srgb_hex(0x6d410f)
		p.secondary_l2 = srgb_hex(0x995b16)
		p.secondary_f1 = srgb_hex(0x664507)
		p.secondary_f2 = srgb_hex(0x8c6305)

		p.accent_d2 = srgb_hex(0x26190b)
		p.accent_d1 = srgb_hex(0x4d3217)
		p.accent    = srgb_hex(0x754c22)
		p.accent_l1 = srgb_hex(0x9d662d)
		p.accent_l2 = srgb_hex(0xc47f39)

		p.error  = srgb_hex(0xb83d14)
		p.shadow = srgb_hex(0x000000, f32(0x44) / 255.0)

		p.textinput_special = srgb_hex(0xa07204)
		p.textinput_hit     = srgb_hex(0x8c6305)
		p.name_color        = srgb_hex(0x995b16)
		p.value_color       = srgb_hex(0x130b03)

		p.slow_key_srgb = srgb_rgb(0xcc8b00)
		p.fast_key_srgb = srgb_rgb(0x8cc64e)
		p.effort        = srgb_hex(0x956eff)

		p.chart_speed      = srgb_hex(0x9ab762)
		p.chart_accuracy   = srgb_hex(0xf47321)
		p.chart_complexity = srgb_hex(0xc58892)
		p.chart_threshold  = srgb_hex(0xe07f6c)
		p.chart_hist_h     = srgb_hex(0x8f857e)
		p.chart_hist_m     = srgb_hex(0xca652b)
		p.chart_hist_r     = srgb_hex(0xc8667e)

		p.zone_pinky       = srgb_hex(0xb0c057)
		p.zone_ring        = srgb_hex(0xcdbc1b)
		p.zone_middle      = srgb_hex(0xfcbe21)
		p.zone_left_index  = srgb_hex(0xa8ae6a)
		p.zone_right_index = srgb_hex(0xe0976c)
		p.zone_thumb       = srgb_hex(0xe27f3b)
	}

	// Derive semantic tokens from theme.less
	p.bg        = p.primary
	p.text      = p.secondary
	p.text_f1   = p.secondary_f1
	p.text_f2   = p.secondary_f2
	p.separator = p.primary_d1

	p.textinput      = p.secondary
	p.textinput_miss = p.error
	p.cursor_fg      = p.bg
	p.cursor_bg      = p.textinput

	p.value_more = srgb_hex(0x2a7e21)
	p.value_less = srgb_hex(0xa1464e)

	p.kb_frame       = p.primary_d1
	p.kb_button      = p.primary
	p.kb_button_down = p.secondary
	p.kb_symbol      = p.secondary
	p.kb_symbol_down = p.primary
	p.kb_dead        = srgb_hex(0xcc0000)
	p.kb_ligature    = srgb_hex(0x6666ff)
	p.kb_pointer     = srgb_hex(0x4ba0f2)

	p.chart_frame      = p.primary_d2
	p.daily_goal_bar   = p.primary_l2
	p.daily_goal_frame = p.primary_d2

	p.button_fg       = p.primary_l2
	p.button_bg       = p.accent
	p.button_focus_bg = p.accent_l2

	p.menu_fg          = p.primary_l2
	p.menu_bg          = p.accent_l1
	p.menu_hover_bg    = p.accent_l2
	p.menu_selected_bg = p.accent_d1

	p.popup_fg = p.text
	p.popup_bg = p.bg

	return p
}

// Syncs Keybr's active color palette into Sati's built-in widget theme so
// text_input right-click context menus and built-in controls match Keybr.
sync_sati_theme :: proc(p: Palette) {
	tp := sati.Theme_Palette{
		color_background         = p.bg,
		color_recessed           = p.primary_d1,
		color_input              = p.primary_d1,
		color_sidebar            = p.primary_d1,
		color_header             = p.primary_l1,
		color_menu               = p.popup_bg,
		color_surface            = p.primary_l1,
		color_hovered            = p.primary_l1,
		color_pressed            = p.primary_d1,
		color_line               = p.separator,
		color_border             = p.separator,
		color_border_hovered     = p.accent,
		color_menu_border        = p.separator,
		color_text               = p.popup_fg,
		color_text_bright        = p.popup_fg,
		color_text_secondary     = p.text_f1,
		color_text_muted         = p.text_f2,
		color_text_subtle        = p.text_f2,
		color_text_disabled      = p.text_f2,
		color_accent             = p.accent,
		color_primary            = p.accent,
		color_primary_hovered    = p.accent,
		color_primary_pressed    = p.accent,
		color_accent_border      = p.accent,
		color_accent_text        = p.popup_fg,
		color_selected           = p.primary_l1,
		color_selected_border    = p.accent,
		color_selection_inactive = p.primary_d1,
		color_focus_border       = p.accent,
		color_text_selection     = with_alpha(p.accent, 0.35),
		color_danger             = p.value_less,
		color_danger_border      = p.value_less,
		color_danger_fill        = with_alpha(p.value_less, 0.2),
		color_danger_hovered     = p.value_less,
		color_danger_pressed     = p.value_less,
		color_folder             = p.accent,
		color_scroll_thumb       = with_alpha(p.text_f2, 0.5),
		color_success            = p.value_more,
		color_success_fill       = with_alpha(p.value_more, 0.2),
		color_warning            = p.accent,
		color_warning_fill       = with_alpha(p.accent, 0.2),
		color_info               = p.accent,
		color_info_fill          = with_alpha(p.accent, 0.2),
	}
	sati.set_theme(sati.Theme{name = "keybr", dark = tp, light = tp}, .Dark)
}
