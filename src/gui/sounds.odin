package main

// 1:1 port of @keybr/textinput-sounds powered by sati_multimedia.
// All 34 upstream MP3 clips are pre-decoded to 48kHz mono s16le PCM and embedded
// via #load for zero-allocation, zero-latency polyphonic playback.

import "core:slice"
import "core:sync"
import krand "keybr:rand"
import cfg "keybr:settings"
import ti "keybr:textinput"
import mm "sati_mm:."

@(private = "file")
SND_BLIP := #load("../../assets/sounds/blip.pcm")

@(private = "file")
SND_DEFAULT_CLICK := #load("../../assets/sounds/default-click.pcm")

@(private = "file")
SND_MECH1 := [9][]u8{
	#load("../../assets/sounds/mechanical1-click1.pcm"),
	#load("../../assets/sounds/mechanical1-click2.pcm"),
	#load("../../assets/sounds/mechanical1-click3.pcm"),
	#load("../../assets/sounds/mechanical1-click4.pcm"),
	#load("../../assets/sounds/mechanical1-click5.pcm"),
	#load("../../assets/sounds/mechanical1-click6.pcm"),
	#load("../../assets/sounds/mechanical1-click7.pcm"),
	#load("../../assets/sounds/mechanical1-click8.pcm"),
	#load("../../assets/sounds/mechanical1-click9.pcm"),
}

@(private = "file")
SND_MECH2 := [5][]u8{
	#load("../../assets/sounds/mechanical2-click1.pcm"),
	#load("../../assets/sounds/mechanical2-click2.pcm"),
	#load("../../assets/sounds/mechanical2-click3.pcm"),
	#load("../../assets/sounds/mechanical2-click4.pcm"),
	#load("../../assets/sounds/mechanical2-click5.pcm"),
}

@(private = "file")
SND_TYPE1 := [9][]u8{
	#load("../../assets/sounds/typewriter1-click1.pcm"),
	#load("../../assets/sounds/typewriter1-click2.pcm"),
	#load("../../assets/sounds/typewriter1-click3.pcm"),
	#load("../../assets/sounds/typewriter1-click4.pcm"),
	#load("../../assets/sounds/typewriter1-click5.pcm"),
	#load("../../assets/sounds/typewriter1-click6.pcm"),
	#load("../../assets/sounds/typewriter1-click7.pcm"),
	#load("../../assets/sounds/typewriter1-click8.pcm"),
	#load("../../assets/sounds/typewriter1-click9.pcm"),
}

@(private = "file")
SND_TYPE2 := [9][]u8{
	#load("../../assets/sounds/typewriter2-click1.pcm"),
	#load("../../assets/sounds/typewriter2-click2.pcm"),
	#load("../../assets/sounds/typewriter2-click3.pcm"),
	#load("../../assets/sounds/typewriter2-click4.pcm"),
	#load("../../assets/sounds/typewriter2-click5.pcm"),
	#load("../../assets/sounds/typewriter2-click6.pcm"),
	#load("../../assets/sounds/typewriter2-click7.pcm"),
	#load("../../assets/sounds/typewriter2-click8.pcm"),
	#load("../../assets/sounds/typewriter2-click9.pcm"),
}

SOUND_VOICES_MAX :: 16

Sound_Voice :: struct {
	samples: []i16,
	cursor:  int,
	gain:    f32,
	active:  bool, // atomic acquire/release
}

Sound_Player :: struct {
	sink:       mm.Audio_Sink,
	started:    bool,
	failed:     bool,
	voices:     [SOUND_VOICES_MAX]Sound_Voice,
	next_voice: int,
}

@(private = "file")
sound_audio_callback :: proc(output: []u8, format: mm.Audio_Format, user_data: rawptr) {
	_ = format
	sp := (^Sound_Player)(user_data)
	out := slice.reinterpret([]f32, output)
	for i in 0 ..< len(out) {
		out[i] = 0
	}
	if sp == nil do return

	frames := len(out) / 2
	for vi in 0 ..< SOUND_VOICES_MAX {
		v := &sp.voices[vi]
		if !sync.atomic_load_explicit(&v.active, .Acquire) do continue
		rem := len(v.samples) - v.cursor
		n := min(frames, rem)
		g := v.gain * (1.0 / 32768.0)
		for fi in 0 ..< n {
			s := f32(v.samples[v.cursor + fi]) * g
			out[fi * 2] += s
			out[fi * 2 + 1] += s
		}
		v.cursor += n
		if v.cursor >= len(v.samples) {
			sync.atomic_store_explicit(&v.active, false, .Release)
		}
	}
	for i in 0 ..< len(out) {
		out[i] = clamp(out[i], f32(-1.0), f32(1.0))
	}
}

@(private = "file")
sound_player_ensure_started :: proc(sp: ^Sound_Player) -> bool {
	if sp.started do return true
	if sp.failed do return false

	fmt_stereo := mm.Audio_Format{
		sample_format  = .Float,
		channel_count  = 2,
		channel_config = mm.CHANNEL_CONFIG_STEREO,
		sample_rate    = 48_000,
	}
	if !mm.audio_sink_init(&sp.sink, fmt_stereo) {
		sp.failed = true
		return false
	}
	if !mm.audio_sink_start_callback(&sp.sink, sound_audio_callback, sp) {
		mm.audio_sink_destroy(&sp.sink)
		sp.failed = true
		return false
	}
	sp.started = true
	return true
}

@(private = "file")
sound_player_trigger :: proc(sp: ^Sound_Player, pcm_bytes: []u8, volume: f32) {
	if len(pcm_bytes) < 2 || volume <= 0.0001 do return
	if !sound_player_ensure_started(sp) do return

	samples := slice.reinterpret([]i16, pcm_bytes[:len(pcm_bytes) & ~int(1)])
	// Find an inactive voice slot, or steal the oldest slot
	slot := -1
	for i in 0 ..< SOUND_VOICES_MAX {
		idx := (sp.next_voice + i) % SOUND_VOICES_MAX
		if !sync.atomic_load_explicit(&sp.voices[idx].active, .Acquire) {
			slot = idx
			break
		}
	}
	if slot < 0 {
		slot = sp.next_voice
		sync.atomic_store_explicit(&sp.voices[slot].active, false, .Release)
	}
	sp.next_voice = (slot + 1) % SOUND_VOICES_MAX

	v := &sp.voices[slot]
	v.samples = samples
	v.cursor = 0
	v.gain = clamp(volume, f32(0.0), f32(1.0))
	sync.atomic_store_explicit(&v.active, true, .Release)
}

sound_player_play_click :: proc(sp: ^Sound_Player, theme: cfg.Sound_Theme, volume: f64, rng: ^krand.Rng) {
	clip: []u8
	switch theme {
	case .Default:
		clip = SND_DEFAULT_CLICK
	case .Mechanical_1:
		clip, _ = krand.random_sample(SND_MECH1[:], rng)
	case .Mechanical_2:
		clip, _ = krand.random_sample(SND_MECH2[:], rng)
	case .Typewriter_1:
		clip, _ = krand.random_sample(SND_TYPE1[:], rng)
	case .Typewriter_2:
		clip, _ = krand.random_sample(SND_TYPE2[:], rng)
	}
	sound_player_trigger(sp, clip, f32(volume))
}

// Exact 1:1 port of keybr-textinput-sounds/lib/player.ts makeSoundPlayer().
sound_player_play_feedback :: proc(
	sp: ^Sound_Player,
	s: cfg.Sound_Settings,
	fb: ti.Feedback,
	rng: ^krand.Rng,
) {
	switch s.play_sounds {
	case .None:
		return
	case .All:
		#partial switch fb {
		case .Succeeded, .Recovered:
			sound_player_play_click(sp, s.sound_theme, s.sound_volume, rng)
		case .Failed:
			sound_player_trigger(sp, SND_BLIP, f32(s.sound_volume))
		}
	case .Errors_Only:
		if fb == .Failed {
			sound_player_trigger(sp, SND_BLIP, f32(s.sound_volume))
		}
	case .Keys_Only:
		if fb == .Succeeded || fb == .Recovered {
			sound_player_play_click(sp, s.sound_theme, s.sound_volume, rng)
		}
	}
}

sound_player_destroy :: proc(sp: ^Sound_Player) {
	if sp.started {
		mm.audio_sink_destroy(&sp.sink)
		sp.started = false
	}
}
