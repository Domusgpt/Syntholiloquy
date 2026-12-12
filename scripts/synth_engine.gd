class_name SynthEngine
extends Node

signal note_triggered(midi: float, velocity: float, norm_x: float, norm_y: float)

const SAMPLE_RATE := 24000.0         # Exact 1/2 of 48kHz WebAudio -> zero fractional resampling artifacts
const BUFFER_LENGTH := 0.60          # 600ms ring buffer capacity (generous headroom on WebAssembly)
const INITIAL_LEAD_DESKTOP := 0.130  # 130ms desktop queue (~7.8 frames at 60fps)
const INITIAL_LEAD_WEB := 0.220      # 220ms Web/Chrome queue (immune to AudioWorklet bursts & frame jitter)
const MAX_LEAD_SEC := 0.380          # Adaptive ceiling if slow device ever skips
const SUB_BLOCK_SIZE := 256          # 10.6ms fixed sub-blocks -> smooth 94Hz modulation & zero zipper noise
const MAX_FILL_PER_FRAME := 1536     # Cap per-frame synthesis to prevent lag-frame death spirals
const MAX_VOICES := 12
const SCOPE_SIZE := 256
const MAX_DELAY_SAMPLES := 30000     # 1.25s stereo tempo-synced delay at 24kHz (supports 1/4 at 60 BPM)
const LIM_LOOKAHEAD := 96            # 4.0ms true lookahead at 24kHz for transparent zero-clip limiting
const SIN_LUT_SIZE := 4096
const SIN_LUT_MASK := 4095

enum DelaySyncMode {
	FREE = 0,
	QUARTER = 1,
	EIGHTH = 2,
	DOTTED_EIGHTH = 3,
	SIXTEENTH = 4,
}

const DELAY_SYNC_NAMES := ["FREE", "1/4", "1/8", "1/8D", "1/16"]
const DELAY_SYNC_BEATS := [0.0, 1.0, 0.5, 0.75, 0.25]

enum LfoWaveform {
	SINE = 0,
	TRIANGLE = 1,
	SAW = 2,
	SQUARE = 3,
	SAMPLE_HOLD = 4,
}

const LFO_WAVE_NAMES := ["SIN", "TRI", "SAW", "SQR", "S&H"]
const LFO_SYNC_NAMES := ["1/1", "1/2", "1/4", "1/4T", "1/8", "1/8D", "1/16"]
const LFO_SYNC_BEATS := [4.0, 2.0, 1.0, 0.666667, 0.5, 0.75, 0.25]

# Core synthesis parameters
@export var waveform: int = SynthPresets.Waveform.SINE
@export var scale_mode: int = SynthPresets.ScaleMode.FREE
@export var root_semitone: int = 0           # 0..11 (0 = C, 9 = A, etc.)
@export var octave: int = 0
@export var filter_mode: int = SynthPresets.FilterMode.LOWPASS
@export var filter_cutoff: float = 0.50    # 0.0 .. 1.0 (0.50 = neutral center bias for 4-pole ladder)
@export var filter_res: float = 0.18       # 0.0 .. 1.0
@export var filter_env_amt: float = 0.15   # 0.0 .. 1.0
@export var sub_level: float = 0.15        # 0.0 .. 1.0
@export var detune: float = 0.12           # 0.0 .. 1.0 (stereo unison spread)
@export var glide_amount: float = 0.45     # 0.0 (instant) .. 1.0 (slow liquid)

# ADSR envelope
@export var env_attack: float = 0.03
@export var env_decay: float = 0.22
@export var env_sustain: float = 0.85
@export var env_release: float = 0.24

# Chord & Arpeggiator
@export var chord_mode: int = SynthPresets.ChordMode.OFF
@export var chord_prog_index: int = 0        # 0=OFF, 1..6=curated smart progression styles
@export var smart_chord_enabled: bool = false
@export var prog_step_mode: int = 0          # 0=BAR SYNC, 1=ON TOUCH
@export var prog_variation: int = 0
@export var arp_enabled: bool = false
@export var arp_mode: int = SynthPresets.ArpMode.UP
@export var arp_rate: int = SynthPresets.ArpRate.SIXTEENTH
@export var arp_octaves: int = 2           # 1 .. 3
@export var arp_rhythm_length: int = 8     # 8 or 16 steps
@export var arp_rhythm_preset: int = 0     # -1 = CUSTOM, 0..N-1 = preset index
@export var arp_gate_length: float = 0.72  # 0.15 .. 0.98
@export var arp_swing: float = 0.0         # 0.0 .. 0.35 (even/odd step shuffle)
@export var arp_latch: bool = false        # Hold/latch arpeggiator chord after releasing keys
var arp_rhythm_steps: PackedInt32Array = PackedInt32Array([2, 1, 1, 1, 2, 1, 1, 1, 2, 1, 1, 1, 2, 1, 1, 1])
var arp_pool_size: int = 0                 # Live count of held/latched notes feeding the arpeggiator

# Effects
@export var overdrive: float = 0.14
@export var bitcrush: float = 0.0          # 0.0 .. 1.0
@export var vinyl_enabled: bool = false
@export var vinyl_warmth: float = 0.0      # 0.0 .. 1.0 (tape saturation, HF roll-off, wow/flutter)
@export var vinyl_crackle: float = 0.0     # 0.0 .. 1.0 (vinyl dust crackle & warm tape hiss)
@export var chorus_mix: float = 0.28       # 0.0 .. 1.0 (drives native 48kHz AudioEffectChorus)
@export var reverb_enabled: bool = true    # 3D Spatial Room Reverb ON/OFF bypass toggle
@export var reverb_mix: float = 0.35       # 0.0 .. 1.0 (3D early reflections + native 48kHz stereo tail)
@export var reverb_room_size: float = 0.72 # 0.0 .. 1.0 (scales decay time & 3D early reflection spacing)
@export var reverb_damping: float = 0.42   # 0.0 .. 1.0 (HF absorption / lowpass in reverb feedback loop)
@export var reverb_stereo_width: float = 1.25 # 0.0 (Mono) .. 2.0 (Ultra-Wide M/S 3D spatial spread)
@export var reverb_preset: int = SynthPresets.ReverbPreset.HALL
@export var echo_enabled: bool = true
@export var echo_mix: float = 0.48
@export var echo_time: float = 0.34        # 0.08 .. 1.00 seconds (used when delay_sync_mode == FREE)
@export var echo_feedback: float = 0.52    # 0.0 .. 0.86
@export var delay_sync_mode: int = DelaySyncMode.DOTTED_EIGHTH
@export var delay_damping: float = 0.42    # 0.0 (bright) .. 1.0 (warm dark analog high-cut)
@export var delay_ping_pong: bool = true   # true = Ping-Pong L<->R; false = Dual Stereo
@export var lfo_depth: float = 0.25
@export var lfo_rate: float = 5.2

# Auto-Sweeping Filter Resonance LFO Module (FX/SPACE Rack)
@export var res_sweep_enabled: bool = false
@export var res_sweep_rate: float = 0.45    # 0.08 .. 8.0 Hz
@export var res_sweep_depth: float = 0.62   # 0.0 .. 1.0 (0% .. 100%)

# Assignable Dual-LFO Modulation Matrix (Filter Cutoff, Pitch, Stereo Pan)
@export var lfo1_enabled: bool = true
@export var lfo1_waveform: int = LfoWaveform.SINE
@export var lfo1_sync: bool = false
@export var lfo1_rate_hz: float = 2.4
@export var lfo1_sync_div: int = 2          # 1/4 note
@export var lfo1_to_cutoff: float = 0.20    # 0.0 .. 1.0
@export var lfo1_to_pitch: float = 0.0      # 0.0 .. 1.0 (up to +/- 2.5 semitones)
@export var lfo1_to_pan: float = 0.0        # 0.0 .. 1.0

@export var lfo2_enabled: bool = true
@export var lfo2_waveform: int = LfoWaveform.TRIANGLE
@export var lfo2_sync: bool = true
@export var lfo2_rate_hz: float = 0.75
@export var lfo2_sync_div: int = 1          # 1/2 note
@export var lfo2_to_cutoff: float = 0.0     # 0.0 .. 1.0
@export var lfo2_to_pitch: float = 0.0      # 0.0 .. 1.0
@export var lfo2_to_pan: float = 0.24       # 0.0 .. 1.0

@export var drone_hold: bool = false
@export var theremin_mode: bool = false
@export var master_volume: float = 0.72

# Master Spatial 3D Panner & Stereo Width
@export var spatial_x: float = 0.0         # -1.0 (Left) .. 1.0 (Right)
@export var spatial_z: float = 0.0         # -1.0 (Rear/Deep) .. 1.0 (Front/Near)
@export var stereo_width: float = 1.0      # 0.0 (Mono) .. 2.0 (Ultra-Wide)

# Master Sidechain Compressor (linked to Beat Pad kick drum)
@export var sidechain_enabled: bool = true
@export var sidechain_depth: float = 0.68    # 0.0 .. 1.0 (ducking depth / amount)
@export var sidechain_release: float = 0.22  # 0.05 .. 0.75 seconds (pump release curve)

# Master Output Rack: Input Gain -> Warm Tube Saturation Drive -> Brickwall Limiter
@export var master_input_gain_db: float = 0.0     # -12.0 .. +12.0 dB
@export var master_tube_drive: float = 0.18       # 0.0 .. 1.0 (warm asymmetric harmonic tube saturation)
@export var master_limiter_enabled: bool = true   # Brickwall limiter ON by default
@export var master_ceiling_db: float = -0.3       # -6.0 .. -0.1 dBFS brickwall ceiling

# Shared clock & recorder references (set by Main)
var beat_engine: BeatEngine
var midi_recorder: MidiRecorder
var stem_exporter: StemExporter
var stem_capture_active: bool = false

# Real-time modulation from GyroController
var mod_pitch_bend: float = 0.0      # semitones
var mod_vibrato: float = 0.0         # 0..1
var mod_filter_offset: float = 0.0   # -0.5..0.5
var mod_echo_offset: float = 0.0     # -0.3..0.35
var mod_delay_fb_offset: float = 0.0 # -0.32..0.36 (gyro tilt warp for stereo delay feedback)
var mod_bitcrush_offset: float = 0.0 # 0.0..0.72 (gyro roll warp for bitcrush distortion)
var mod_wobble_offset: float = 0.0   # 0..0.35
var mod_tilt_x: float = 0.0          # -1..1 raw gyro tilt X
var mod_tilt_y: float = 0.0          # -1..1 raw gyro tilt Y

# Real-time modulation from external Hardware MIDI (Pitch Bend & CC1 Mod Wheel)
var midi_pitch_bend: float = 0.0     # semitones (additive with gyro/XY/macros)
var midi_mod_wheel: float = 0.0      # 0..1 (CC1 -> vibrato & LFO depth)
var _last_midi_freq: float = 0.0     # Tracks last MIDI note frequency for legato glide

# Customizable Multi-Touch XY Performance Pad modulation
enum XyParam {
	FILTER_CUTOFF = 0,
	RESONANCE = 1,
	REVERB_DEPTH = 2,
	ECHO_MIX = 3,
	STEREO_WIDTH = 4,
	DRIVE_WARMTH = 5,
	LFO_RATE = 6,
	PITCH_BEND = 7,
	UNISON_DETUNE = 8,
}

var xy_x_param: int = XyParam.FILTER_CUTOFF
var xy_y_param: int = XyParam.RESONANCE
var xy_x_val: float = 0.5
var xy_y_val: float = 0.5
var xy_weight: float = 0.0

# XY Preset Morph (State A <-> State B real-time soundscape interpolation)
enum MorphYTarget {
	BRIGHTNESS = 0,
	RESONANCE = 1,
	REVERB_DEPTH = 2,
	ECHO_MIX = 3,
	DRIVE_WARMTH = 4,
	STEREO_WIDTH = 5,
	LFO_RATE = 6,
	UNISON_DETUNE = 7,
}

var preset_morph_active: bool = false
var preset_morph_t: float = 0.5        # 0.0 = State A, 1.0 = State B
var preset_morph_y: float = 0.5        # 0.0..1.0 Y-axis expression / macro
var preset_morph_y_target: int = MorphYTarget.BRIGHTNESS
var _pm_a: Dictionary = {}
var _pm_b: Dictionary = {}
var _sm_pm_t: float = 0.5
var _sm_pm_y: float = 0.5
var _sm_pm_blend: float = 0.0
var _morph_audition_on: bool = false

# Intelligent Generative Arpeggiator telemetry
var gen_touch_velocity: float = 0.22
var gen_chord_label: String = "Cm"
var _gen_vel_target: float = 0.18
var _gen_bar_step: int = 0
var _gen_bar_accum: float = 0.0
var _gen_step_counter: int = 0
var _gen_active_chord: Dictionary = {}
var _gen_tie_step: bool = false
var _gen_cache_key: int = -1

# Performance Macros (held or toggled from HUD)
var macro_riser: bool = false
var macro_drop: bool = false
var macro_space: bool = false
var _macro_riser_env: float = 0.0
var _macro_drop_env: float = 0.0
var _macro_space_env: float = 0.0

# Oscilloscope & meter readouts for visuals
var scope_samples := PackedFloat32Array()
var rms_level: float = 0.0
var echo_level_l: float = 0.0
var echo_level_r: float = 0.0
var sidechain_gr: float = 0.0        # 0.0 (idle) .. 1.0 (max ducking reduction)
var sidechain_gr_db: float = 0.0     # 0.0 down to -18.4 dB
var limiter_gr: float = 0.0          # 0.0 .. 1.0 brickwall limiter gain reduction telemetry
var limiter_gr_db: float = 0.0       # 0.0 down to -24.0 dB
var output_peak_lin: float = 0.0     # Linear output peak magnitude
var output_peak_db: float = -60.0    # Output peak in dBFS
var output_clipping: bool = false    # True if limiter is bypassed and peaks exceed 0 dBFS
var lfo1_phase: float = 0.0
var lfo1_value: float = 0.0
var lfo2_phase: float = 0.0
var lfo2_value: float = 0.0
var lfo_cutoff_mod_live: float = 0.0
var lfo_pitch_mod_live: float = 0.0
var lfo_pan_mod_live: float = 0.0
var effective_filter_cutoff_live: float = 0.55
var effective_res_live: float = 0.18
var res_sweep_phase: float = 0.0
var res_sweep_value: float = 0.0
var effective_delay_fb_live: float = 0.52
var effective_bitcrush_live: float = 0.0
var active_voice_count: int = 0
var primary_freq: float = 0.0
var primary_volume: float = 0.0
var primary_note: String = "---"
var arp_step_visual: int = 0
var arp_rhythm_step: int = 0
var prog_step: int = 0
var prog_chord_label: String = ""
var _prog_time_accum: float = 0.0
var _sm_prog_root_mult: float = 1.0
var _sm_c2_mult: float = 1.0
var _sm_c3_mult: float = 1.0
var _sm_c4_mult: float = 1.0
var _sm_c5_mult: float = 1.0
var _last_chord_prog_index: int = 1
var _prog_touch_primed: bool = false

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _bus_chorus: AudioEffectChorus
var _bus_reverb: AudioEffectReverb
var _bus_stereo_enhance: AudioEffectStereoEnhance
var _buffer_capacity: int = int(SAMPLE_RATE * BUFFER_LENGTH)
var _target_lead_sec: float = INITIAL_LEAD_DESKTOP
var _last_skips: int = 0
var _voices: Array[SynthVoice] = []
var _active_voices: Array[SynthVoice] = []
var _push_buf := PackedVector2Array()

# Zero-allocation per-frame visual voices cache & chord scratch buffer
var _visual_voices_pool: Array[Dictionary] = []
var _visual_voices_out: Array[Dictionary] = []
var _visual_voices_frame: int = -1
var _chord_semis_buf: Array[float] = []

# Pre-allocated block scratch buffers (voice-outer / sample-inner -> 4x faster in GDScript WASM!)
var _mix_l := PackedFloat32Array()
var _mix_r := PackedFloat32Array()
var _stem_lead_l := PackedFloat32Array()
var _stem_lead_r := PackedFloat32Array()
var _stem_bass_l := PackedFloat32Array()
var _stem_bass_r := PackedFloat32Array()
var _stem_pad_l := PackedFloat32Array()
var _stem_pad_r := PackedFloat32Array()
var _blk_arp_amp := PackedFloat32Array()
var _blk_pitch := PackedFloat32Array()
var _blk_wf := PackedFloat32Array()
var _blk_bend := PackedFloat32Array()

# Smoothed global parameters (de-zippered -> zero clicks or steps)
var _sm_pitch_bend: float = 0.0
var _sm_filter_offset: float = 0.0
var _sm_filter_cutoff: float = 0.50
var _sm_filter_env: float = 0.15
var _sm_vibrato: float = 0.0
var _sm_lfo_depth: float = 0.25
var _sm_lfo_rate: float = 5.2
var _sm_res: float = 0.18
var _sm_res_sweep_wet: float = 0.0
var _sm_res_sweep_rate: float = 0.45
var _sm_res_sweep_depth: float = 0.62
var _res_sweep_cutoff_mod: float = 0.0
var _sm_drive: float = 0.14
var _sm_sub: float = 0.15
var _sm_detune: float = 0.12
var _sm_bitcrush: float = 0.0
var _sm_vinyl_wet: float = 0.0
var _sm_vinyl_warmth: float = 0.0
var _sm_vinyl_crackle: float = 0.0
var _sm_wow_semi: float = 0.0
var _sm_chorus: float = 0.28
var _sm_reverb: float = 0.35
var _sm_echo_mix: float = 0.48
var _sm_echo_fb: float = 0.52
var _sm_delay_damp: float = 0.42
var _sm_ping_pong: float = 1.0
var _sm_master_vol: float = 0.72
var _sm_spatial_x: float = 0.0
var _sm_spatial_z: float = 0.0
var _sm_stereo_width: float = 1.0
var _sp_lp_l: float = 0.0
var _sp_lp_r: float = 0.0
var _sp_shadow_l: float = 0.0
var _sp_shadow_r: float = 0.0
var _sp_allpass_s: float = 0.0
var _sp_side_lp: float = 0.0
var _sm_lp_w: float = 1.0
var _sm_bp_w: float = 0.0
var _sm_hp_w: float = 0.0
var _sm_sc_wet: float = 1.0
var _sm_sc_depth: float = 0.68
var _sm_sc_release: float = 0.22
var _sc_env: float = 0.0
var _sc_trig_level: float = 0.0
var _sc_hold_samples: int = 0
var _sm_poly_scale: float = 1.0
var _last_bus_chorus_wet: float = -1.0
var _last_bus_reverb_wet: float = -1.0
var _last_bus_rev_room: float = -1.0
var _last_bus_rev_damp: float = -1.0
var _last_bus_rev_spread: float = -1.0
var _last_bus_rev_hipass: float = -1.0
var _last_bus_rev_pdfb: float = -1.0
var _last_bus_rev_pdms: float = -1.0
var _last_bus_stereo_pull: float = -1.0
var _sm_rev_enabled: float = 1.0
var _sm_rev_room_size: float = 0.72
var _sm_rev_damping: float = 0.42
var _sm_rev_stereo_width: float = 1.25
var _sm_rev_spread: float = 0.92
var _sm_rev_hipass: float = 0.14
var _sm_rev_predelay_fb: float = 0.16
var _sm_rev_wet_scale: float = 0.56
var _sm_rev_dry_duck: float = 0.18
var _sm_rev_chorus_boost: float = 0.0
var _sm_rev_delay_tone: float = 0.42
var _sm_rev_echo_fb_bias: float = 0.0
var _rev_predelay_current: float = 32.0
var _rev_predelay_target: float = 32.0
var _rev_switch_dip: float = 1.0
var _rev_switch_phase: int = 0   # 0=steady, 1=dipping wet before tap swap, 2=swelling back
var _is_idle_clean: bool = true

# 3D Spatial Room Early Reflections & Cross-Channel M/S Width (pre-allocated, zero GC, click-free)
const ER_BUF_SIZE := 4096
const ER_BUF_MASK := 4095
var _er_buf_l := PackedFloat32Array()
var _er_buf_r := PackedFloat32Array()
var _er_write_idx: int = 0
var _er_lp_l: float = 0.0
var _er_lp_r: float = 0.0
var _er_ap_s: float = 0.0
var _er_tail_samples: int = 0
var _sm_er_wet: float = 0.0
var _sm_er_scale: float = 0.78
var _sm_er_damp: float = 0.42
var _sm_er_width: float = 1.25

# Click-free live waveform, unison, chord & preset crossfade state
var _active_wf: int = SynthPresets.Waveform.SINE
var _wf_xfade: float = 1.0
var _wf_switching: bool = false
var _sm_unison_wet: float = 1.0
var _sm_chord_wet: float = 0.0
var _sm_chord_hi_wet: float = 1.0
var _preset_dip_env: float = 1.0
var _preset_dip_phase: int = 0   # 0=steady, 1=micro-dip, 2=smooth recover

# Tempo-synced stereo / ping-pong tape delay (smooth linear interp + damped tanh feedback)
var _delay_left := PackedFloat32Array()
var _delay_right := PackedFloat32Array()
var _delay_write_idx: int = 0
var _smooth_delay_samples: float = 8160.0
var _echo_wet_env: float = 1.0
var _delay_lp_l: float = 0.0
var _delay_lp_r: float = 0.0
var _delay_hp_l: float = 0.0
var _delay_hp_r: float = 0.0
var _echo_tail_samples: int = 0

# Musical lowpass-smoothed bitcrush sample-and-hold
var _crush_counter: float = 0.0
var _crush_hold_l: float = 0.0
var _crush_hold_r: float = 0.0
var _crush_smooth_l: float = 0.0
var _crush_smooth_r: float = 0.0

# Vinyl warmth, analog tape saturation, HF roll-off, wow/flutter & dust crackle state
var _wow_phase: float = 0.0
var _flutter_phase: float = 0.0
var _tape_lp_l: float = 0.0
var _tape_lp_r: float = 0.0
var _tape_warm_l: float = 0.0
var _tape_warm_r: float = 0.0
var _vinyl_rng_l: int = 0x13579BDF
var _vinyl_rng_r: int = 0x2468ACE1
var _vinyl_hiss_l: float = 0.0
var _vinyl_hiss_r: float = 0.0
var _vinyl_pop_l: float = 0.0
var _vinyl_pop_r: float = 0.0

# Arpeggiator clock & click-free pluck envelope
var _arp_sample_accum: float = 0.0
var _arp_seq_idx: int = 0
var _arp_dir: int = 1
var _arp_step_parity: int = 0
var _sm_arp_swing: float = 0.0
var _arp_rhythm_cursor: int = 0
var _arp_step_rest: bool = false
var _arp_step_tie: bool = false
var _arp_step_accent: float = 1.0
var _arp_accent_env: float = 1.0
var _arp_gate_env: float = 1.0
var _arp_pluck_stage: int = 0   # 0=idle/open, 1=attack, 2=decay
var _arp_pluck_env: float = 1.0
var _arp_current_offset_semi: float = 0.0
var _arp_target_pitch_mult: float = 1.0
var _arp_smooth_pitch_mult: float = 1.0
var _arp_rng_seed: int = 0x51A37C11
var _arp_was_active_midi: bool = false
var _arp_midi_gate_open: bool = false
var _arp_pool_midis := PackedFloat32Array()
var _arp_pool_orders := PackedInt32Array()
var _arp_pool_count: int = 0
var _arp_pool_active: bool = false
var _arp_pool_target_freq: float = 220.0
var _arp_pool_smooth_freq: float = 220.0
var _arp_leader_voice: SynthVoice = null
var _arp_latch_wait_fresh: bool = false
var _last_prog_step_midi: int = -1

# Laser Harp scheduled arpeggio burst queue
var _harp_arp_queue: Array[Dictionary] = []
var _harp_voice_seq: int = 0
var _seq_voice_seq: int = 0
var _chord_strum_queue: Array[Dictionary] = []
var _llm_voice_seq: int = 0

# Master DC blocker, Tube Saturation stage & 4ms lookahead brickwall limiter
var _dc_x_l: float = 0.0
var _dc_y_l: float = 0.0
var _dc_x_r: float = 0.0
var _dc_y_r: float = 0.0
var _sm_in_gain: float = 1.0
var _sm_tube_drive: float = 0.18
var _sm_lim_wet: float = 1.0
var _sm_lim_ceil: float = 0.96605
var _tube_lp_l: float = 0.0
var _tube_lp_r: float = 0.0
var _tube_dc_xl: float = 0.0
var _tube_dc_yl: float = 0.0
var _tube_dc_xr: float = 0.0
var _tube_dc_yr: float = 0.0
var _lim_env: float = 1.0
var _lim_la_l := PackedFloat32Array()
var _lim_la_r := PackedFloat32Array()
var _lim_la_idx: int = 0

var _lfo_phase: float = 0.0
var _vib_phase: float = 0.0
var _sm_lfo1_val: float = 0.0
var _sm_lfo2_val: float = 0.0
var _lfo1_sh_val: float = 0.0
var _lfo2_sh_val: float = 0.0
var _lfo_rng: int = 0x3C6EF35F
var _sm_lfo1_cut: float = 0.20
var _sm_lfo1_pitch: float = 0.0
var _sm_lfo1_pan: float = 0.0
var _sm_lfo2_cut: float = 0.0
var _sm_lfo2_pitch: float = 0.0
var _sm_lfo2_pan: float = 0.24
var _sm_lfo_pitch_semi: float = 0.0
var _sm_lfo_pan_mod: float = 0.0
var _scope_write_idx: int = 0
var _color_counter: int = 0
var _touch_seq: int = 0
var _sin_lut := PackedFloat32Array()


class SynthVoice:
	var id: String = ""
	var midi_key: String = ""
	var midi_anchor: int = -1
	var active: bool = false
	var held_by_drone: bool = false
	var held_by_arp_latch: bool = false
	var arp_solo_gain: float = 1.0
	var is_harp_pluck: bool = false
	var is_theremin: bool = false
	var is_midi_note: bool = false
	var raw_midi_note: int = 60
	var stem_role: int = 0    # 0=LEAD, 1=BASS, 2=PADS
	var last_touch_order: int = 0
	var auto_release_timer: float = -1.0
	var norm_x: float = 0.5
	var norm_y: float = 0.5
	var target_freq: float = 220.0
	var current_freq: float = 220.0
	var target_amp: float = 0.0
	var smooth_target_amp: float = 0.0
	var current_amp: float = 0.0
	var env_stage: int = 0    # 0=idle, 1=attack, 2=decay/sustain, 3=release
	var env_val: float = 0.0
	var target_cutoff: float = 0.65
	var current_cutoff: float = 0.65
	var target_pan: float = 0.0
	var current_pan: float = 0.0
	var pan_l: float = 0.7071
	var pan_r: float = 0.7071
	var prev_pan_l: float = 0.7071
	var prev_pan_r: float = 0.7071
	# Click-free voice-steal micro-fadeout tail
	var last_out_l: float = 0.0
	var last_out_r: float = 0.0
	var steal_l: float = 0.0
	var steal_r: float = 0.0
	var steal_env: float = 0.0
	# Smoothly interpolated 4-pole resonant multimode ladder filter coefficients
	var lad_g: float = 0.35
	var lad_k: float = 0.5
	var lad_inited: bool = false
	# Oscillator phases
	var phase: float = 0.0
	var phase_det_l: float = 0.31
	var phase_det_r: float = 0.67
	var phase_sub: float = 0.0
	var phase_c2: float = 0.19
	var phase_c3: float = 0.53
	var phase_c4: float = 0.79
	var phase_c5: float = 0.37
	var mod_phase: float = 0.0
	# 4-pole ZDF analog ladder integrator states
	var lad_s1: float = 0.0
	var lad_s2: float = 0.0
	var lad_s3: float = 0.0
	var lad_s4: float = 0.0
	var color_index: int = 0
	# Laser Harp physical pluck dynamics & tactile hold expression
	var harp_hold_id: String = ""
	var harp_pluck_env: float = 0.0
	var harp_pluck_decay_c: float = 0.9985
	var harp_snap_amt: float = 0.0
	var harp_bright_amt: float = 0.0
	var harp_flt_boost: float = 0.0
	var harp_body_res: float = 0.0
	var harp_bend_semi: float = 0.0
	var harp_target_bend: float = 0.0
	var harp_vib_amt: float = 0.0
	var harp_vib_phase: float = 0.0
	var harp_noise_state: int = 0x13579BDF


func _ready() -> void:
	process_priority = -20
	_target_lead_sec = INITIAL_LEAD_WEB if OS.has_feature("web") else INITIAL_LEAD_DESKTOP
	_sin_lut.resize(SIN_LUT_SIZE)
	var lut_step := TAU / float(SIN_LUT_SIZE)
	for i in range(SIN_LUT_SIZE):
		_sin_lut[i] = sin(float(i) * lut_step)
	scope_samples.resize(SCOPE_SIZE)
	scope_samples.fill(0.0)
	_arp_pool_midis.resize(MAX_VOICES)
	_arp_pool_midis.fill(60.0)
	_arp_pool_orders.resize(MAX_VOICES)
	_arp_pool_orders.fill(0)
	_delay_left.resize(MAX_DELAY_SAMPLES)
	_delay_left.fill(0.0)
	_delay_right.resize(MAX_DELAY_SAMPLES)
	_delay_right.fill(0.0)
	_lim_la_l.resize(LIM_LOOKAHEAD)
	_lim_la_l.fill(0.0)
	_lim_la_r.resize(LIM_LOOKAHEAD)
	_lim_la_r.fill(0.0)
	_er_buf_l.resize(ER_BUF_SIZE)
	_er_buf_l.fill(0.0)
	_er_buf_r.resize(ER_BUF_SIZE)
	_er_buf_r.fill(0.0)

	_smooth_delay_samples = clampf(get_effective_delay_seconds() * SAMPLE_RATE, 960.0, float(MAX_DELAY_SAMPLES - 8))
	_echo_wet_env = 1.0 if echo_enabled else 0.0
	_active_wf = waveform
	_sync_smoothed_defaults()

	for i in range(MAX_VOICES):
		var v := SynthVoice.new()
		v.color_index = i % SynthPresets.VOICE_COLORS.size()
		v.phase_det_l = fmod(float(i) * 0.23 + 0.31, 1.0)
		v.phase_det_r = fmod(float(i) * 0.37 + 0.67, 1.0)
		_voices.append(v)
		_visual_voices_pool.append({
			"id": "",
			"norm_x": 0.5,
			"norm_y": 0.5,
			"amp": 0.0,
			"vol": 0.0,
			"freq": 220.0,
			"note": "---",
			"drone": false,
			"active": false,
			"harp": false,
			"theremin": false,
			"color": Color.CYAN,
		})

	_player = AudioStreamPlayer.new()
	_player.name = "SynthStreamPlayer"
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = BUFFER_LENGTH
	_player.stream = gen
	# Generators can only stream. On web, Godot 4.3+ defaults players to
	# "sample" playback (audio/general/default_playback_type.web), which cannot
	# play a generator and would log a warning before falling back.
	_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_player.volume_db = -1.2
	add_child(_player)

	call_deferred("_deferred_start_audio")


func get_effective_delay_seconds() -> float:
	if delay_sync_mode == DelaySyncMode.FREE:
		return clampf(echo_time, 0.05, 1.15)
	var shared_bpm := beat_engine.bpm if beat_engine != null else 118.0
	var idx := clampi(delay_sync_mode, 1, DELAY_SYNC_BEATS.size() - 1)
	var beats: float = DELAY_SYNC_BEATS[idx]
	return clampf((60.0 / maxf(shared_bpm, 60.0)) * beats, 0.05, 1.18)


func get_effective_lfo_hz(lfo_idx: int) -> float:
	var shared_bpm := beat_engine.bpm if beat_engine != null else 118.0
	if lfo_idx == 1:
		if lfo1_sync:
			var div_i := clampi(lfo1_sync_div, 0, LFO_SYNC_BEATS.size() - 1)
			return clampf((shared_bpm / 60.0) / float(LFO_SYNC_BEATS[div_i]), 0.08, 24.0)
		return clampf(lfo1_rate_hz, 0.10, 16.0)
	if lfo2_sync:
		var div_i2 := clampi(lfo2_sync_div, 0, LFO_SYNC_BEATS.size() - 1)
		return clampf((shared_bpm / 60.0) / float(LFO_SYNC_BEATS[div_i2]), 0.08, 24.0)
	return clampf(lfo2_rate_hz, 0.10, 16.0)


func _eval_lfo_waveform(wf: int, ph: float, sh_val: float) -> float:
	match wf:
		LfoWaveform.SINE:
			return sin(ph * TAU)
		LfoWaveform.TRIANGLE:
			return 1.0 - 4.0 * absf(ph - 0.5)
		LfoWaveform.SAW:
			return 2.0 * ph - 1.0
		LfoWaveform.SQUARE:
			return 1.0 if ph < 0.5 else -1.0
		_:
			return sh_val


func _advance_lfo_matrix(block_dt: float, xy_lfo_rate_override: float = -1.0) -> void:
	var param_c := 1.0 - exp(-block_dt * 38.0)
	var slew_c := 1.0 - exp(-block_dt * 120.0)  # ~8ms de-click slew for SQR / SAW / S&H edges

	var hz1 := get_effective_lfo_hz(1)
	if xy_lfo_rate_override > 0.0 and not lfo1_sync:
		hz1 = lerpf(hz1, clampf(xy_lfo_rate_override, 0.10, 16.0), xy_weight)
	var next_p1 := lfo1_phase + hz1 * block_dt
	if next_p1 >= 1.0:
		next_p1 = fmod(next_p1, 1.0)
		_lfo_rng = (_lfo_rng * 1664525 + 1013904223) & 0x7FFFFFFF
		_lfo1_sh_val = (float(_lfo_rng & 0xFFFF) * 0.0000305185) - 1.0
	lfo1_phase = next_p1

	var hz2 := get_effective_lfo_hz(2)
	var next_p2 := lfo2_phase + hz2 * block_dt
	if next_p2 >= 1.0:
		next_p2 = fmod(next_p2, 1.0)
		_lfo_rng = (_lfo_rng * 1664525 + 1013904223) & 0x7FFFFFFF
		_lfo2_sh_val = (float(_lfo_rng & 0xFFFF) * 0.0000305185) - 1.0
	lfo2_phase = next_p2

	var raw1 := _eval_lfo_waveform(lfo1_waveform, lfo1_phase, _lfo1_sh_val) if lfo1_enabled else 0.0
	var raw2 := _eval_lfo_waveform(lfo2_waveform, lfo2_phase, _lfo2_sh_val) if lfo2_enabled else 0.0
	_sm_lfo1_val += (raw1 - _sm_lfo1_val) * slew_c
	_sm_lfo2_val += (raw2 - _sm_lfo2_val) * slew_c
	lfo1_value = _sm_lfo1_val
	lfo2_value = _sm_lfo2_val

	var en1 := 1.0 if lfo1_enabled else 0.0
	var en2 := 1.0 if lfo2_enabled else 0.0
	var tgt_l1_cut := clampf(lfo1_to_cutoff, 0.0, 1.0) * en1
	var tgt_l1_pit := clampf(lfo1_to_pitch, 0.0, 1.0) * en1
	var tgt_l1_pan := clampf(lfo1_to_pan, 0.0, 1.0) * en1
	var tgt_l2_cut := clampf(lfo2_to_cutoff, 0.0, 1.0) * en2
	var tgt_l2_pit := clampf(lfo2_to_pitch, 0.0, 1.0) * en2
	var tgt_l2_pan := clampf(lfo2_to_pan, 0.0, 1.0) * en2
	if _sm_pm_blend > 0.001 and not _pm_a.is_empty() and not _pm_b.is_empty():
		var t := _sm_pm_t
		var mb := _sm_pm_blend
		tgt_l1_cut = lerpf(tgt_l1_cut, lerpf(float(_pm_a["lfo1_cut"]), float(_pm_b["lfo1_cut"]), t), mb)
		tgt_l1_pit = lerpf(tgt_l1_pit, lerpf(float(_pm_a["lfo1_pitch"]), float(_pm_b["lfo1_pitch"]), t), mb)
		tgt_l1_pan = lerpf(tgt_l1_pan, lerpf(float(_pm_a["lfo1_pan"]), float(_pm_b["lfo1_pan"]), t), mb)
		tgt_l2_cut = lerpf(tgt_l2_cut, lerpf(float(_pm_a["lfo2_cut"]), float(_pm_b["lfo2_cut"]), t), mb)
		tgt_l2_pit = lerpf(tgt_l2_pit, lerpf(float(_pm_a["lfo2_pitch"]), float(_pm_b["lfo2_pitch"]), t), mb)
		tgt_l2_pan = lerpf(tgt_l2_pan, lerpf(float(_pm_a["lfo2_pan"]), float(_pm_b["lfo2_pan"]), t), mb)
	_sm_lfo1_cut += (tgt_l1_cut - _sm_lfo1_cut) * param_c
	_sm_lfo1_pitch += (tgt_l1_pit - _sm_lfo1_pitch) * param_c
	_sm_lfo1_pan += (tgt_l1_pan - _sm_lfo1_pan) * param_c
	_sm_lfo2_cut += (tgt_l2_cut - _sm_lfo2_cut) * param_c
	_sm_lfo2_pitch += (tgt_l2_pit - _sm_lfo2_pitch) * param_c
	_sm_lfo2_pan += (tgt_l2_pan - _sm_lfo2_pan) * param_c

	lfo_cutoff_mod_live = (_sm_lfo1_val * _sm_lfo1_cut + _sm_lfo2_val * _sm_lfo2_cut) * 0.46
	lfo_pitch_mod_live = (_sm_lfo1_val * _sm_lfo1_pitch + _sm_lfo2_val * _sm_lfo2_pitch) * 2.5
	lfo_pan_mod_live = clampf((_sm_lfo1_val * _sm_lfo1_pan + _sm_lfo2_val * _sm_lfo2_pan) * 0.85, -0.92, 0.92)
	_sm_lfo_pitch_semi = lfo_pitch_mod_live
	_sm_lfo_pan_mod = lfo_pan_mod_live


func _advance_res_sweep(block_dt: float, base_res: float) -> float:
	var param_c := 1.0 - exp(-block_dt * 38.0)
	var target_wet := 1.0 if res_sweep_enabled else 0.0
	_sm_res_sweep_wet += (target_wet - _sm_res_sweep_wet) * param_c
	_sm_res_sweep_rate += (clampf(res_sweep_rate, 0.08, 8.0) - _sm_res_sweep_rate) * param_c
	_sm_res_sweep_depth += (clampf(res_sweep_depth, 0.0, 1.0) - _sm_res_sweep_depth) * param_c

	res_sweep_phase = fmod(res_sweep_phase + _sm_res_sweep_rate * block_dt, 1.0)
	var raw_sin := sin(res_sweep_phase * TAU)
	res_sweep_value = raw_sin

	var sw_amt := clampf(_sm_res_sweep_wet * _sm_res_sweep_depth, 0.0, 1.0)
	if sw_amt <= 0.0005:
		_res_sweep_cutoff_mod = 0.0
		effective_res_live = clampf(base_res, 0.0, 0.95)
		return effective_res_live

	var sweep_uni := 0.5 + 0.5 * raw_sin
	var sweep_min := clampf(base_res * 0.40, 0.02, 0.45)
	var sweep_max := clampf(maxf(base_res, 0.24) + (0.94 - maxf(base_res, 0.24)) * 0.88, 0.40, 0.94)
	var target_sweep := lerpf(sweep_min, sweep_max, sweep_uni)
	var eff_res := clampf(lerpf(base_res, target_sweep, sw_amt), 0.0, 0.95)
	# Subtle sympathetic resonant peak drift in phase with the Q swell
	_res_sweep_cutoff_mod = raw_sin * sw_amt * 0.12
	effective_res_live = eff_res
	return eff_res


func _bind_synth_bus() -> void:
	var bus_idx := AudioServer.get_bus_index(&"Synth")
	if bus_idx != -1:
		if _player != null:
			_player.bus = &"Synth"
		for i in range(AudioServer.get_bus_effect_count(bus_idx)):
			var fx := AudioServer.get_bus_effect(bus_idx, i)
			if fx is AudioEffectChorus and _bus_chorus == null:
				_bus_chorus = fx as AudioEffectChorus
			elif fx is AudioEffectReverb and _bus_reverb == null:
				_bus_reverb = fx as AudioEffectReverb
			elif fx is AudioEffectStereoEnhance and _bus_stereo_enhance == null:
				_bus_stereo_enhance = fx as AudioEffectStereoEnhance


func _sync_smoothed_defaults() -> void:
	_sm_lfo_depth = lfo_depth
	_sm_lfo_rate = lfo_rate
	_sm_lfo1_cut = lfo1_to_cutoff if lfo1_enabled else 0.0
	_sm_lfo1_pitch = lfo1_to_pitch if lfo1_enabled else 0.0
	_sm_lfo1_pan = lfo1_to_pan if lfo1_enabled else 0.0
	_sm_lfo2_cut = lfo2_to_cutoff if lfo2_enabled else 0.0
	_sm_lfo2_pitch = lfo2_to_pitch if lfo2_enabled else 0.0
	_sm_lfo2_pan = lfo2_to_pan if lfo2_enabled else 0.0
	_sm_filter_cutoff = filter_cutoff
	_sm_filter_env = filter_env_amt
	_sm_res = filter_res
	_sm_res_sweep_wet = 1.0 if res_sweep_enabled else 0.0
	_sm_res_sweep_rate = clampf(res_sweep_rate, 0.08, 8.0)
	_sm_res_sweep_depth = clampf(res_sweep_depth, 0.0, 1.0)
	_res_sweep_cutoff_mod = 0.0
	effective_res_live = clampf(filter_res, 0.0, 0.95)
	_sm_drive = overdrive
	_sm_sub = sub_level
	_sm_detune = detune
	_sm_bitcrush = bitcrush
	_sm_vinyl_wet = 1.0 if vinyl_enabled else 0.0
	_sm_vinyl_warmth = vinyl_warmth
	_sm_vinyl_crackle = vinyl_crackle
	_sm_chorus = chorus_mix
	_sm_reverb = reverb_mix
	_sm_rev_enabled = 1.0 if reverb_enabled else 0.0
	_sm_rev_room_size = clampf(reverb_room_size, 0.0, 1.0)
	_sm_rev_damping = clampf(reverb_damping, 0.0, 1.0)
	_sm_rev_stereo_width = clampf(reverb_stereo_width, 0.0, 2.0)
	_sm_er_wet = (reverb_mix * (0.20 + 0.16 * _sm_rev_room_size)) if reverb_enabled else 0.0
	_sm_er_scale = lerpf(0.26, 1.0, _sm_rev_room_size)
	_sm_er_damp = _sm_rev_damping
	_sm_er_width = _sm_rev_stereo_width
	_sm_echo_mix = echo_mix
	_sm_echo_fb = echo_feedback
	_sm_delay_damp = clampf(delay_damping, 0.0, 1.0)
	_sm_ping_pong = 1.0 if delay_ping_pong else 0.0
	_sm_master_vol = master_volume
	_sm_spatial_x = spatial_x
	_sm_spatial_z = spatial_z
	_sm_stereo_width = stereo_width
	_sm_lp_w = 1.0 if filter_mode == SynthPresets.FilterMode.LOWPASS else 0.0
	_sm_bp_w = 1.0 if filter_mode == SynthPresets.FilterMode.BANDPASS else 0.0
	_sm_hp_w = 1.0 if filter_mode == SynthPresets.FilterMode.HIGHPASS else 0.0
	_sm_sc_wet = 1.0 if sidechain_enabled else 0.0
	_sm_sc_depth = clampf(sidechain_depth, 0.0, 1.0)
	_sm_sc_release = clampf(sidechain_release, 0.04, 0.75)
	_sm_in_gain = db_to_linear(clampf(master_input_gain_db, -12.0, 12.0))
	_sm_tube_drive = clampf(master_tube_drive, 0.0, 1.0)
	_sm_lim_wet = 1.0 if master_limiter_enabled else 0.0
	_sm_lim_ceil = db_to_linear(clampf(master_ceiling_db, -6.0, -0.1))
	set_reverb_preset(reverb_preset, true)


func set_xy_morph(x_param_id: int, x_val: float, y_param_id: int, y_val: float, weight: float) -> void:
	xy_x_param = x_param_id
	xy_y_param = y_param_id
	xy_x_val = clampf(x_val, 0.0, 1.0)
	xy_y_val = clampf(y_val, 0.0, 1.0)
	xy_weight = clampf(weight, 0.0, 1.0)


func clear_xy_morph() -> void:
	xy_weight = 0.0


static func _normalize_preset_for_morph(p: Dictionary) -> Dictionary:
	var rev_idx := clampi(int(p.get("reverb_preset", SynthPresets.ReverbPreset.HALL)), 0, SynthPresets.REVERB_PRESETS.size() - 1)
	var rp: Dictionary = SynthPresets.get_reverb_preset(rev_idx)
	var rev_en := 0.0 if rev_idx == SynthPresets.ReverbPreset.OFF else (1.0 if bool(p.get("reverb_enabled", true)) else 0.0)
	var l1_en := 1.0 if bool(p.get("lfo1_enabled", false)) else 0.0
	var l2_en := 1.0 if bool(p.get("lfo2_enabled", false)) else 0.0
	return {
		"waveform": clampi(int(p.get("waveform", SynthPresets.Waveform.SINE)), 0, SynthPresets.WAVEFORM_NAMES.size() - 1),
		"filter_mode": clampi(int(p.get("filter_mode", SynthPresets.FilterMode.LOWPASS)), 0, SynthPresets.FILTER_NAMES.size() - 1),
		"filter_cutoff": clampf(float(p.get("filter_cutoff", 0.50)), 0.02, 0.98),
		"filter_res": clampf(float(p.get("filter_res", 0.18)), 0.0, 0.94),
		"filter_env": clampf(float(p.get("filter_env", 0.15)), 0.0, 1.0),
		"sub_level": clampf(float(p.get("sub_level", 0.15)), 0.0, 1.0),
		"detune": clampf(float(p.get("detune", 0.12)), 0.0, 1.0),
		"overdrive": clampf(float(p.get("overdrive", 0.14)), 0.0, 1.0),
		"bitcrush": clampf(float(p.get("bitcrush", 0.0)), 0.0, 0.92),
		"vinyl_wet": 1.0 if bool(p.get("vinyl_enabled", false)) else 0.0,
		"vinyl_warmth": clampf(float(p.get("vinyl_warmth", 0.0)), 0.0, 1.0),
		"vinyl_crackle": clampf(float(p.get("vinyl_crackle", 0.0)), 0.0, 1.0),
		"chorus_mix": clampf(float(p.get("chorus_mix", 0.25)), 0.0, 1.0),
		"reverb_enabled": rev_en,
		"reverb_mix": clampf(float(p.get("reverb_mix", 0.30)), 0.0, 1.0),
		"reverb_room_size": clampf(float(p.get("reverb_room_size", rp.get("room_size", 0.72))), 0.0, 1.0),
		"reverb_damping": clampf(float(p.get("reverb_damping", rp.get("damping", 0.42))), 0.0, 1.0),
		"reverb_stereo_width": clampf(float(p.get("reverb_stereo_width", rp.get("stereo_width", 1.25))), 0.0, 2.0),
		"rev_spread": clampf(float(rp.get("spread", 0.92)), 0.0, 1.0),
		"rev_hipass": clampf(float(rp.get("hipass", 0.14)), 0.0, 1.0),
		"rev_wet_scale": clampf(float(rp.get("wet_scale", 0.56)), 0.0, 0.92),
		"rev_dry_duck": clampf(float(rp.get("dry_duck", 0.18)), 0.0, 0.50),
		"rev_chorus_boost": float(rp.get("chorus_boost", 0.0)) * rev_en,
		"rev_echo_fb_bias": float(rp.get("echo_fb_bias", 0.0)) * rev_en,
		"echo_enabled": 1.0 if bool(p.get("echo_enabled", true)) else 0.0,
		"echo_mix": clampf(float(p.get("echo_mix", 0.42)), 0.0, 1.0),
		"echo_feedback": clampf(float(p.get("echo_feedback", 0.48)), 0.0, 0.84),
		"delay_damping": clampf(float(p.get("delay_damping", 0.42)), 0.0, 1.0),
		"delay_ping_pong": 1.0 if bool(p.get("delay_ping_pong", true)) else 0.0,
		"lfo_depth": clampf(float(p.get("lfo_depth", 0.22)), 0.0, 1.0),
		"lfo_rate": clampf(float(p.get("lfo_rate", 4.0)), 0.4, 14.0),
		"lfo1_cut": clampf(float(p.get("lfo1_to_cutoff", 0.15)), 0.0, 1.0) * l1_en,
		"lfo1_pitch": clampf(float(p.get("lfo1_to_pitch", 0.0)), 0.0, 1.0) * l1_en,
		"lfo1_pan": clampf(float(p.get("lfo1_to_pan", 0.0)), 0.0, 1.0) * l1_en,
		"lfo2_cut": clampf(float(p.get("lfo2_to_cutoff", 0.0)), 0.0, 1.0) * l2_en,
		"lfo2_pitch": clampf(float(p.get("lfo2_to_pitch", 0.0)), 0.0, 1.0) * l2_en,
		"lfo2_pan": clampf(float(p.get("lfo2_to_pan", 0.20)), 0.0, 1.0) * l2_en,
		"glide": clampf(float(p.get("glide", 0.25)), 0.0, 1.0),
		"attack": clampf(float(p.get("attack", 0.02)), 0.005, 0.6),
		"decay": clampf(float(p.get("decay", 0.22)), 0.04, 1.2),
		"sustain": clampf(float(p.get("sustain", 0.78)), 0.1, 1.0),
		"release": clampf(float(p.get("release", 0.26)), 0.04, 1.4),
	}


func set_preset_morph_states(preset_a: Dictionary, preset_b: Dictionary) -> void:
	_pm_a = _normalize_preset_for_morph(preset_a)
	_pm_b = _normalize_preset_for_morph(preset_b)


func set_preset_morph(active: bool, morph_t: float, y_val: float, y_target: int) -> void:
	preset_morph_active = active
	preset_morph_t = clampf(morph_t, 0.0, 1.0)
	preset_morph_y = clampf(y_val, 0.0, 1.0)
	preset_morph_y_target = clampi(y_target, 0, MorphYTarget.UNISON_DETUNE)


func set_morph_audition(enabled: bool) -> void:
	if _morph_audition_on == enabled:
		return
	_morph_audition_on = enabled
	if enabled:
		ensure_audio_started()
		# Lush sustained 3-voice chord (root, fifth, upper minor/major 3rd) for live morph sculpting
		var nx_notes: Array[float] = [0.1667, 0.4583, 0.6250]
		for k in range(nx_notes.size()):
			trigger_or_update_voice("morph_aud_%d" % k, nx_notes[k], 0.34)
	else:
		for k in range(3):
			release_voice("morph_aud_%d" % k)


func is_morph_audition_active() -> bool:
	return _morph_audition_on


static func xy_norm_to_pitch_bend_semi(norm_val: float) -> float:
	var centered := (clampf(norm_val, 0.0, 1.0) - 0.5) * 2.0  # -1..1
	if absf(centered) < 0.04:
		return 0.0
	var scaled := (absf(centered) - 0.04) / 0.96
	return signf(centered) * scaled * 12.0


func _get_xy_param_norm(param_id: int) -> float:
	if xy_weight <= 0.0005:
		return -1.0
	var match_x := (xy_x_param == param_id)
	var match_y := (xy_y_param == param_id)
	if match_x and match_y:
		return (xy_x_val + xy_y_val) * 0.5
	if match_x:
		return xy_x_val
	if match_y:
		return xy_y_val
	return -1.0


func trigger_sidechain_pulse(velocity: float = 1.0) -> void:
	var vel := clampf(velocity, 0.25, 1.0)
	_sc_trig_level = maxf(_sc_trig_level, vel)
	_sc_hold_samples = int(SAMPLE_RATE * 0.016)


func report_touch_velocity(vel: float) -> void:
	var v := clampf(vel, 0.0, 1.0)
	_gen_vel_target = maxf(_gen_vel_target * 0.72, v)
	gen_touch_velocity = lerpf(gen_touch_velocity, _gen_vel_target, 0.42)


func get_effective_pitch_bend_semitones() -> float:
	return _sm_pitch_bend


func _get_primary_active_voice() -> SynthVoice:
	var best: SynthVoice = null
	var best_order := -1
	for v in _voices:
		if v.active and v.last_touch_order >= best_order:
			best_order = v.last_touch_order
			best = v
	if best == null:
		for v in _voices:
			if v.held_by_drone:
				return v
	return best


func get_effective_midi_pitch_bend_semitones() -> float:
	var pb := _sm_pitch_bend + _sm_lfo_pitch_semi
	var pv := _get_primary_active_voice()
	if pv != null:
		if pv.is_theremin and pv.midi_anchor >= 0:
			var cur_midi := SynthPresets.norm_x_to_midi(pv.norm_x, SynthPresets.ScaleMode.FREE, octave, root_semitone)
			pb += (cur_midi - float(pv.midi_anchor))
		elif pv.is_harp_pluck and not pv.harp_hold_id.is_empty():
			pb += pv.harp_bend_semi
	return pb


func get_effective_midi_cutoff_norm() -> float:
	var base_cut := effective_filter_cutoff_live
	var pv := _get_primary_active_voice()
	if pv != null:
		return clampf(base_cut * 0.55 + pv.current_cutoff * 0.45, 0.0, 1.0)
	return clampf(base_cut, 0.0, 1.0)


func get_effective_midi_expression_norm() -> float:
	var pv := _get_primary_active_voice()
	if pv != null:
		if pv.is_theremin:
			return clampf(pv.smooth_target_amp, 0.02, 1.0)
		return clampf(pv.target_amp, 0.15, 1.0)
	return 1.0


func get_effective_midi_mod_norm() -> float:
	var m := clampf(_sm_vibrato + midi_mod_wheel * 0.85 + _sm_lfo_depth * 0.35 + (_sm_lfo1_pitch + _sm_lfo2_pitch) * 0.40, 0.0, 1.0)
	var pv := _get_primary_active_voice()
	if pv != null and pv.is_harp_pluck and pv.harp_vib_amt > 0.005:
		m = maxf(m, clampf(pv.harp_vib_amt * 2.0, 0.0, 1.0))
	return m


func _get_voice_base_midi(v: SynthVoice) -> float:
	if v.is_midi_note:
		return SynthPresets.snap_midi_to_scale(float(v.raw_midi_note + octave * 12), scale_mode, root_semitone)
	var eff_scale := SynthPresets.ScaleMode.FREE if (v.is_theremin or theremin_mode) else scale_mode
	return SynthPresets.norm_x_to_midi(v.norm_x, eff_scale, octave, root_semitone)


func get_effective_resonance_norm() -> float:
	return clampf(effective_res_live, 0.0, 1.0)


func get_effective_reverb_norm() -> float:
	return clampf(_sm_reverb, 0.0, 1.0)


func get_effective_chorus_norm() -> float:
	return clampf(_sm_chorus, 0.0, 1.0)


func get_gm_program_for_patch() -> int:
	if theremin_mode:
		return 79  # Ocarina / Theremin pure lead
	match waveform:
		SynthPresets.Waveform.SINE:
			return 88 if env_attack > 0.08 else 80  # New Age Pad / Square-Sine Lead
		SynthPresets.Waveform.TRIANGLE:
			return 89 if env_release > 0.35 else 82 # Warm Pad / Calliope Lead
		SynthPresets.Waveform.SAWTOOTH:
			return 38 if (octave < 0 or sub_level > 0.55) else 81 # Synth Bass 1 / Saw Lead
		SynthPresets.Waveform.SQUARE:
			return 80  # Lead 1 (Square)
		SynthPresets.Waveform.HYPER_FM:
			return 98  # FX 3 (Crystal)
		_:
			return 81


func capture_active_voices_for_midi() -> void:
	if midi_recorder == null or not midi_recorder.recording:
		return
	for v in _voices:
		if not (v.active or v.held_by_drone):
			continue
		if v.midi_key.is_empty():
			continue
		if v.is_theremin:
			var tm := SynthPresets.norm_x_to_midi(v.norm_x, SynthPresets.ScaleMode.FREE, octave, root_semitone)
			v.midi_anchor = clampi(int(round(tm)), 0, 127)
			midi_recorder.record_source_notes(v.midi_key, [v.midi_anchor], maxf(v.target_amp, 0.25), 0)
		elif v.is_harp_pluck:
			if v.midi_anchor >= 0:
				midi_recorder.record_source_notes(v.midi_key, [v.midi_anchor], maxf(v.target_amp, 0.25), 0)
		elif not arp_enabled:
			var bm := _get_voice_base_midi(v)
			var notes := _compute_voice_midi_notes(v, bm)
			midi_recorder.record_source_notes(v.midi_key, notes, maxf(v.target_amp, 0.35), 0)


func _compute_voice_midi_notes(v: SynthVoice, base_midi_f: float) -> Array[int]:
	if v.is_theremin or v.is_harp_pluck:
		return [clampi(int(round(base_midi_f)), 0, 127)]
	if arp_enabled:
		return []
	var root_shift := 0.0
	var chord_semis: Array[float] = SynthPresets.get_chord_semitones(chord_mode, scale_mode)
	if is_smart_chord_active():
		var prog_chord := _get_active_prog_chord()
		if not prog_chord.is_empty():
			root_shift = float(prog_chord.get("root", 0.0))
			var raw_semis: Array = prog_chord.get("semis", [0.0, 3.0, 7.0])
			var typed_semis: Array[float] = []
			for s_val in raw_semis:
				typed_semis.append(float(s_val))
			chord_semis = typed_semis
	var out: Array[int] = []
	for s in chord_semis:
		var mn := clampi(int(round(base_midi_f + root_shift + s)), 0, 127)
		if not out.has(mn):
			out.append(mn)
	if out.is_empty():
		out.append(clampi(int(round(base_midi_f + root_shift)), 0, 127))
	return out


func _sync_midi_for_held_voices() -> void:
	if midi_recorder == null or not midi_recorder.recording:
		return
	if arp_enabled:
		return
	for v in _voices:
		if (v.active or v.held_by_drone) and not (v.is_harp_pluck or v.is_theremin) and not v.midi_key.is_empty():
			var base_midi := _get_voice_base_midi(v)
			var notes := _compute_voice_midi_notes(v, base_midi)
			midi_recorder.record_source_notes(v.midi_key, notes, maxf(v.target_amp, 0.35))


func set_reverb_preset(idx: int, instant: bool = false) -> void:
	reverb_preset = clampi(idx, 0, SynthPresets.REVERB_PRESETS.size() - 1)
	var rp: Dictionary = SynthPresets.get_reverb_preset(reverb_preset)
	if reverb_preset == SynthPresets.ReverbPreset.OFF:
		reverb_enabled = false
		if instant:
			_sm_rev_enabled = 0.0
			_sm_er_wet = 0.0
		return
	reverb_enabled = true
	reverb_room_size = clampf(float(rp.get("room_size", 0.72)), 0.0, 1.0)
	reverb_damping = clampf(float(rp.get("damping", 0.42)), 0.0, 1.0)
	reverb_stereo_width = clampf(float(rp.get("stereo_width", 1.25)), 0.0, 2.0)
	var target_pd := float(rp.get("predelay_msec", 32.0))
	_rev_predelay_target = target_pd
	if instant:
		_sm_rev_enabled = 1.0
		_sm_rev_room_size = reverb_room_size
		_sm_rev_damping = reverb_damping
		_sm_rev_stereo_width = reverb_stereo_width
		_sm_rev_spread = float(rp.get("spread", 0.92))
		_sm_rev_hipass = float(rp.get("hipass", 0.14))
		_sm_rev_predelay_fb = float(rp.get("predelay_feedback", 0.16))
		_sm_rev_wet_scale = float(rp.get("wet_scale", 0.56))
		_sm_rev_dry_duck = float(rp.get("dry_duck", 0.18))
		_sm_rev_chorus_boost = float(rp.get("chorus_boost", 0.0))
		_sm_rev_delay_tone = float(rp.get("delay_tone", 0.42))
		_sm_rev_echo_fb_bias = float(rp.get("echo_fb_bias", 0.0))
		_sm_er_scale = lerpf(0.26, 1.0, reverb_room_size)
		_sm_er_damp = reverb_damping
		_sm_er_width = reverb_stereo_width
		_rev_predelay_current = target_pd
		_rev_switch_dip = 1.0
		_rev_switch_phase = 0
		if _bus_reverb != null:
			_bus_reverb.predelay_msec = _rev_predelay_current
			_last_bus_rev_pdms = _rev_predelay_current
	elif absf(_rev_predelay_target - _rev_predelay_current) > 0.5:
		# Smoothly duck wet send -> swap predelay tap at quiet trough -> swell back (zero clicks!)
		_rev_switch_phase = 1


func get_reverb_preset_data() -> Dictionary:
	return SynthPresets.get_reverb_preset(reverb_preset)


func get_reverb_preset_name() -> String:
	return str(get_reverb_preset_data().get("name", "HALL"))


func _deferred_start_audio() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_bind_synth_bus()
	ensure_audio_started()


func ensure_audio_started() -> void:
	if _player == null:
		return
	if _bus_chorus == null or _bus_reverb == null:
		_bind_synth_bus()
	if not _player.playing:
		_player.play()
		_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _playback != null:
			var avail := _playback.get_frames_available()
			if avail > 0:
				_buffer_capacity = avail
			_last_skips = _playback.get_skips()
			var prefill := mini(avail, int(SAMPLE_RATE * _target_lead_sec))
			if prefill > 0:
				_fill_audio_chunked(prefill)
	elif _playback == null:
		_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback


## Read-only audio health for diagnostics/telemetry: generator underruns
## (skips) since start and the adaptive buffer lead the engine settled on.
func get_audio_health() -> Dictionary:
	return {
		"playing": _player != null and _player.playing,
		"skips": _playback.get_skips() if _playback != null else 0,
		"lead_ms": int(round(_target_lead_sec * 1000.0)),
	}


func apply_preset(preset: Dictionary) -> void:
	waveform = int(preset.get("waveform", SynthPresets.Waveform.SINE))
	scale_mode = int(preset.get("scale_mode", SynthPresets.ScaleMode.FREE))
	octave = clampi(int(preset.get("octave", 0)), -2, 2)
	filter_mode = int(preset.get("filter_mode", SynthPresets.FilterMode.LOWPASS))
	filter_cutoff = clampf(float(preset.get("filter_cutoff", 0.50)), 0.0, 1.0)
	filter_res = clampf(float(preset.get("filter_res", 0.18)), 0.0, 1.0)
	filter_env_amt = clampf(float(preset.get("filter_env", 0.15)), 0.0, 1.0)
	sub_level = clampf(float(preset.get("sub_level", 0.15)), 0.0, 1.0)
	detune = clampf(float(preset.get("detune", 0.12)), 0.0, 1.0)
	overdrive = clampf(float(preset.get("overdrive", 0.14)), 0.0, 1.0)
	bitcrush = clampf(float(preset.get("bitcrush", 0.0)), 0.0, 1.0)
	vinyl_enabled = bool(preset.get("vinyl_enabled", false))
	vinyl_warmth = clampf(float(preset.get("vinyl_warmth", 0.0)), 0.0, 1.0)
	vinyl_crackle = clampf(float(preset.get("vinyl_crackle", 0.0)), 0.0, 1.0)
	chorus_mix = clampf(float(preset.get("chorus_mix", 0.25)), 0.0, 1.0)
	reverb_mix = clampf(float(preset.get("reverb_mix", 0.30)), 0.0, 1.0)
	if preset.has("reverb_preset"):
		set_reverb_preset(int(preset.get("reverb_preset", SynthPresets.ReverbPreset.HALL)), false)
	if preset.has("reverb_enabled"):
		reverb_enabled = bool(preset.get("reverb_enabled", true))
	if preset.has("reverb_room_size"):
		reverb_room_size = clampf(float(preset.get("reverb_room_size", reverb_room_size)), 0.0, 1.0)
	if preset.has("reverb_damping"):
		reverb_damping = clampf(float(preset.get("reverb_damping", reverb_damping)), 0.0, 1.0)
	if preset.has("reverb_stereo_width"):
		reverb_stereo_width = clampf(float(preset.get("reverb_stereo_width", reverb_stereo_width)), 0.0, 2.0)
	echo_enabled = bool(preset.get("echo_enabled", true))
	echo_mix = clampf(float(preset.get("echo_mix", 0.48)), 0.0, 1.0)
	echo_time = clampf(float(preset.get("echo_time", 0.34)), 0.08, 0.85)
	echo_feedback = clampf(float(preset.get("echo_feedback", 0.54)), 0.0, 0.88)
	if preset.has("delay_sync_mode"):
		delay_sync_mode = clampi(int(preset.get("delay_sync_mode", DelaySyncMode.DOTTED_EIGHTH)), 0, DELAY_SYNC_NAMES.size() - 1)
	if preset.has("delay_damping"):
		delay_damping = clampf(float(preset.get("delay_damping", 0.42)), 0.0, 1.0)
	if preset.has("delay_ping_pong"):
		delay_ping_pong = bool(preset.get("delay_ping_pong", true))
	lfo_depth = clampf(float(preset.get("lfo_depth", 0.25)), 0.0, 1.0)
	lfo_rate = clampf(float(preset.get("lfo_rate", 5.0)), 1.0, 14.0)
	if preset.has("res_sweep_enabled"):
		res_sweep_enabled = bool(preset.get("res_sweep_enabled", false))
	if preset.has("res_sweep_rate"):
		res_sweep_rate = clampf(float(preset.get("res_sweep_rate", 0.45)), 0.08, 8.0)
	if preset.has("res_sweep_depth"):
		res_sweep_depth = clampf(float(preset.get("res_sweep_depth", 0.62)), 0.0, 1.0)
	if preset.has("lfo1_enabled"):
		lfo1_enabled = bool(preset.get("lfo1_enabled", true))
		lfo1_waveform = clampi(int(preset.get("lfo1_waveform", LfoWaveform.SINE)), 0, LFO_WAVE_NAMES.size() - 1)
		lfo1_sync = bool(preset.get("lfo1_sync", false))
		lfo1_rate_hz = clampf(float(preset.get("lfo1_rate_hz", 2.4)), 0.10, 16.0)
		lfo1_sync_div = clampi(int(preset.get("lfo1_sync_div", 2)), 0, LFO_SYNC_NAMES.size() - 1)
		lfo1_to_cutoff = clampf(float(preset.get("lfo1_to_cutoff", 0.20)), 0.0, 1.0)
		lfo1_to_pitch = clampf(float(preset.get("lfo1_to_pitch", 0.0)), 0.0, 1.0)
		lfo1_to_pan = clampf(float(preset.get("lfo1_to_pan", 0.0)), 0.0, 1.0)
	if preset.has("lfo2_enabled"):
		lfo2_enabled = bool(preset.get("lfo2_enabled", true))
		lfo2_waveform = clampi(int(preset.get("lfo2_waveform", LfoWaveform.TRIANGLE)), 0, LFO_WAVE_NAMES.size() - 1)
		lfo2_sync = bool(preset.get("lfo2_sync", true))
		lfo2_rate_hz = clampf(float(preset.get("lfo2_rate_hz", 0.75)), 0.10, 16.0)
		lfo2_sync_div = clampi(int(preset.get("lfo2_sync_div", 1)), 0, LFO_SYNC_NAMES.size() - 1)
		lfo2_to_cutoff = clampf(float(preset.get("lfo2_to_cutoff", 0.0)), 0.0, 1.0)
		lfo2_to_pitch = clampf(float(preset.get("lfo2_to_pitch", 0.0)), 0.0, 1.0)
		lfo2_to_pan = clampf(float(preset.get("lfo2_to_pan", 0.24)), 0.0, 1.0)
	glide_amount = clampf(float(preset.get("glide", 0.35)), 0.0, 1.0)
	env_attack = clampf(float(preset.get("attack", 0.02)), 0.005, 0.6)
	env_decay = clampf(float(preset.get("decay", 0.20)), 0.04, 1.2)
	env_sustain = clampf(float(preset.get("sustain", 0.82)), 0.1, 1.0)
	env_release = clampf(float(preset.get("release", 0.22)), 0.04, 1.4)
	chord_mode = int(preset.get("chord_mode", SynthPresets.ChordMode.OFF))
	arp_enabled = bool(preset.get("arp_enabled", false))
	arp_mode = int(preset.get("arp_mode", SynthPresets.ArpMode.UP))
	arp_rate = int(preset.get("arp_rate", SynthPresets.ArpRate.SIXTEENTH))
	arp_octaves = clampi(int(preset.get("arp_octaves", 2)), 1, 3)
	if preset.has("arp_rhythm_preset"):
		apply_arp_rhythm_preset(int(preset.get("arp_rhythm_preset", 0)))
	if preset.has("arp_rhythm_length"):
		set_arp_rhythm_length(int(preset.get("arp_rhythm_length", 8)))
	if preset.has("arp_gate_length"):
		arp_gate_length = clampf(float(preset.get("arp_gate_length", 0.72)), 0.15, 0.98)
	if preset.has("arp_swing"):
		arp_swing = clampf(float(preset.get("arp_swing", 0.0)), 0.0, 0.35)
	if preset.has("arp_latch"):
		set_arp_latch(bool(preset.get("arp_latch", false)))
	set_drone_hold(bool(preset.get("drone", false)))
	if active_voice_count > 0:
		_preset_dip_phase = 1
	refresh_voice_pitches()


func export_patch_snapshot(preset_name: String, category: String, accent: Color, subtitle: String = "") -> Dictionary:
	var wf_name: String = SynthPresets.WAVEFORM_NAMES[clampi(waveform, 0, SynthPresets.WAVEFORM_NAMES.size() - 1)]
	var flt_name: String = SynthPresets.FILTER_NAMES[clampi(filter_mode, 0, SynthPresets.FILTER_NAMES.size() - 1)]
	var auto_sub := subtitle if not subtitle.is_empty() else ("Custom %s · %s %s" % [category, wf_name, flt_name])
	return {
		"id": "user_%d_%d" % [Time.get_ticks_msec(), randi() % 10000],
		"name": preset_name,
		"category": category,
		"subtitle": auto_sub,
		"is_user": true,
		"waveform": waveform,
		"scale_mode": scale_mode,
		"octave": octave,
		"filter_mode": filter_mode,
		"filter_cutoff": snappedf(filter_cutoff, 0.005),
		"filter_res": snappedf(filter_res, 0.005),
		"filter_env": snappedf(filter_env_amt, 0.005),
		"sub_level": snappedf(sub_level, 0.005),
		"detune": snappedf(detune, 0.005),
		"overdrive": snappedf(overdrive, 0.005),
		"bitcrush": snappedf(bitcrush, 0.005),
		"vinyl_enabled": vinyl_enabled,
		"vinyl_warmth": snappedf(vinyl_warmth, 0.005),
		"vinyl_crackle": snappedf(vinyl_crackle, 0.005),
		"chorus_mix": snappedf(chorus_mix, 0.005),
		"reverb_enabled": reverb_enabled,
		"reverb_mix": snappedf(reverb_mix, 0.005),
		"reverb_room_size": snappedf(reverb_room_size, 0.005),
		"reverb_damping": snappedf(reverb_damping, 0.005),
		"reverb_stereo_width": snappedf(reverb_stereo_width, 0.01),
		"reverb_preset": reverb_preset,
		"echo_enabled": echo_enabled,
		"echo_mix": snappedf(echo_mix, 0.005),
		"echo_time": snappedf(echo_time, 0.005),
		"echo_feedback": snappedf(echo_feedback, 0.005),
		"delay_sync_mode": delay_sync_mode,
		"delay_damping": snappedf(delay_damping, 0.005),
		"delay_ping_pong": delay_ping_pong,
		"lfo_depth": snappedf(lfo_depth, 0.005),
		"lfo_rate": snappedf(lfo_rate, 0.05),
		"res_sweep_enabled": res_sweep_enabled,
		"res_sweep_rate": snappedf(res_sweep_rate, 0.01),
		"res_sweep_depth": snappedf(res_sweep_depth, 0.005),
		"lfo1_enabled": lfo1_enabled,
		"lfo1_waveform": lfo1_waveform,
		"lfo1_sync": lfo1_sync,
		"lfo1_rate_hz": snappedf(lfo1_rate_hz, 0.05),
		"lfo1_sync_div": lfo1_sync_div,
		"lfo1_to_cutoff": snappedf(lfo1_to_cutoff, 0.005),
		"lfo1_to_pitch": snappedf(lfo1_to_pitch, 0.005),
		"lfo1_to_pan": snappedf(lfo1_to_pan, 0.005),
		"lfo2_enabled": lfo2_enabled,
		"lfo2_waveform": lfo2_waveform,
		"lfo2_sync": lfo2_sync,
		"lfo2_rate_hz": snappedf(lfo2_rate_hz, 0.05),
		"lfo2_sync_div": lfo2_sync_div,
		"lfo2_to_cutoff": snappedf(lfo2_to_cutoff, 0.005),
		"lfo2_to_pitch": snappedf(lfo2_to_pitch, 0.005),
		"lfo2_to_pan": snappedf(lfo2_to_pan, 0.005),
		"glide": snappedf(glide_amount, 0.005),
		"attack": snappedf(env_attack, 0.002),
		"decay": snappedf(env_decay, 0.005),
		"sustain": snappedf(env_sustain, 0.005),
		"release": snappedf(env_release, 0.005),
		"chord_mode": chord_mode,
		"arp_enabled": arp_enabled,
		"arp_mode": arp_mode,
		"arp_rate": arp_rate,
		"arp_octaves": arp_octaves,
		"arp_rhythm_preset": arp_rhythm_preset,
		"arp_rhythm_length": arp_rhythm_length,
		"arp_gate_length": snappedf(arp_gate_length, 0.01),
		"arp_swing": snappedf(arp_swing, 0.01),
		"arp_latch": arp_latch,
		"drone": drone_hold,
		"accent": accent,
	}


func trigger_audition_chord() -> void:
	ensure_audio_started()
	var base := SynthPresets.BASE_MIDI + float(octave) * 12.0 + 12.0
	var intervals: Array = [0.0, 4.0, 7.0, 11.0] if scale_mode == SynthPresets.ScaleMode.MAJOR else [0.0, 3.0, 7.0, 10.0]
	for i in range(intervals.size()):
		var nx := clampf(0.22 + float(i) * 0.19, 0.08, 0.92)
		var midi := base + float(intervals[i])
		if i == 0:
			_trigger_single_harp_note(midi, nx, 0.32, 0.42, 0.85, i, 0.55, "")
		else:
			if _harp_arp_queue.size() >= 24:
				_harp_arp_queue.pop_front()
			_harp_arp_queue.append({
				"delay": 0.065 * float(i),
				"midi": midi,
				"norm_x": nx,
				"norm_y": 0.30,
				"dur": 0.38,
				"vel": 0.82 - float(i) * 0.06,
				"color_idx": i,
				"bright": 0.50 + float(i) * 0.10,
			})


func mutate_current_patch() -> void:
	filter_cutoff = clampf(filter_cutoff + randf_range(-0.18, 0.18), 0.14, 0.94)
	filter_res = clampf(filter_res + randf_range(-0.16, 0.18), 0.08, 0.84)
	filter_env_amt = clampf(filter_env_amt + randf_range(-0.18, 0.18), 0.08, 0.90)
	detune = clampf(detune + randf_range(-0.22, 0.22), 0.04, 0.96)
	sub_level = clampf(sub_level + randf_range(-0.16, 0.16), 0.0, 0.88)
	overdrive = clampf(overdrive + randf_range(-0.14, 0.16), 0.04, 0.82)
	chorus_mix = clampf(chorus_mix + randf_range(-0.18, 0.18), 0.05, 0.85)
	reverb_mix = clampf(reverb_mix + randf_range(-0.16, 0.16), 0.10, 0.88)
	echo_mix = clampf(echo_mix + randf_range(-0.16, 0.16), 0.10, 0.78)
	lfo1_to_cutoff = clampf(lfo1_to_cutoff + randf_range(-0.14, 0.16), 0.0, 0.72)
	if randf() < 0.30:
		waveform = randi() % SynthPresets.WAVEFORM_NAMES.size()
	refresh_voice_pitches()


func get_scope_write_idx() -> int:
	return _scope_write_idx


func apply_arp_rhythm_preset(idx: int) -> void:
	var clamped := clampi(idx, 0, SynthPresets.ARP_RHYTHM_PRESETS.size() - 1)
	var p: Dictionary = SynthPresets.ARP_RHYTHM_PRESETS[clamped]
	arp_rhythm_preset = clamped
	arp_rhythm_length = 16 if int(p.get("length", 8)) >= 16 else 8
	arp_gate_length = clampf(float(p.get("gate", 0.72)), 0.15, 0.98)
	var raw_steps: Array = p.get("steps", [])
	if arp_rhythm_steps.size() != 16:
		arp_rhythm_steps.resize(16)
	for i in range(16):
		arp_rhythm_steps[i] = clampi(int(raw_steps[i]), 0, 3) if i < raw_steps.size() else 1


func set_arp_rhythm_step(step_idx: int, state: int) -> void:
	if step_idx < 0 or step_idx >= 16:
		return
	if arp_rhythm_steps.size() != 16:
		arp_rhythm_steps.resize(16)
		arp_rhythm_steps.fill(1)
	arp_rhythm_steps[step_idx] = clampi(state, 0, 3)
	arp_rhythm_preset = -1  # Custom user-edited pattern


func set_arp_rhythm_length(new_len: int) -> void:
	arp_rhythm_length = 16 if new_len >= 16 else 8
	arp_rhythm_step = arp_rhythm_step % arp_rhythm_length


func get_arp_rhythm_preset_name() -> String:
	if arp_rhythm_preset >= 0 and arp_rhythm_preset < SynthPresets.ARP_RHYTHM_PRESETS.size():
		return str(SynthPresets.ARP_RHYTHM_PRESETS[arp_rhythm_preset].get("name", "STRAIGHT"))
	return "CUSTOM"


func set_arp_latch(enabled: bool) -> void:
	arp_latch = enabled
	if not arp_latch:
		clear_arp_latch_voices()


func clear_arp_latch_voices() -> void:
	for v in _voices:
		if v.held_by_arp_latch:
			if midi_recorder != null and not v.midi_key.is_empty():
				midi_recorder.release_source_notes(v.midi_key)
			v.held_by_arp_latch = false
			v.active = false
			v.env_stage = 3
			v.id = ""
			v.midi_key = ""
			v.midi_anchor = -1
	_arp_latch_wait_fresh = false


func has_arp_latch_voices() -> bool:
	for v in _voices:
		if v.held_by_arp_latch:
			return true
	return false


func set_drone_hold(enabled: bool) -> void:
	drone_hold = enabled
	if not drone_hold:
		clear_drone_voices()


func clear_drone_voices() -> void:
	for v in _voices:
		if v.held_by_drone:
			if midi_recorder != null and not v.midi_key.is_empty():
				midi_recorder.release_source_notes(v.midi_key)
			v.held_by_drone = false
			v.active = false
			v.env_stage = 3
			v.id = ""
			v.midi_key = ""
			v.midi_anchor = -1


func has_drone_voices() -> bool:
	for v in _voices:
		if v.held_by_drone:
			return true
	return false


func set_theremin_mode(enabled: bool) -> void:
	theremin_mode = enabled
	refresh_voice_pitches()


static func theremin_norm_y_to_amp(norm_y: float) -> float:
	var vol_norm := clampf(1.0 - norm_y, 0.0, 1.0)
	return pow(vol_norm, 2.2)


func refresh_voice_pitches() -> void:
	for v in _voices:
		if v.active or v.held_by_drone or v.held_by_arp_latch:
			var midi := _get_voice_base_midi(v)
			v.target_freq = SynthPresets.midi_to_freq(midi)
	_sync_midi_for_held_voices()


func get_voice_color(voice_id: String) -> Color:
	var voice := _find_voice_by_id(voice_id)
	if voice != null:
		return SynthPresets.VOICE_COLORS[voice.color_index % SynthPresets.VOICE_COLORS.size()]
	return SynthPresets.VOICE_COLORS[_color_counter % SynthPresets.VOICE_COLORS.size()]


func trigger_or_update_voice(voice_id: String, norm_x: float, norm_y: float) -> void:
	ensure_audio_started()
	var nx := clampf(norm_x, 0.0, 1.0)
	var ny := clampf(norm_y, 0.0, 1.0)
	var is_th := theremin_mode or voice_id.begins_with("theremin")
	var eff_scale := SynthPresets.ScaleMode.FREE if is_th else scale_mode
	var midi := SynthPresets.norm_x_to_midi(nx, eff_scale, octave, root_semitone)
	var freq := SynthPresets.midi_to_freq(midi)

	var amp := 0.0
	var cutoff := 0.65
	var pan := 0.0
	if is_th:
		var vol_norm := clampf(1.0 - ny, 0.0, 1.0)
		amp = pow(vol_norm, 2.2)
		cutoff = clampf(0.36 + 0.58 * pow(vol_norm, 0.80), 0.12, 0.98)
		pan = clampf((nx - 0.5) * 0.95, -0.55, 0.55)
	else:
		var expr := clampf(1.0 - ny, 0.08, 1.0)
		amp = 0.24 + 0.76 * pow(expr, 0.85)
		cutoff = 0.08 + 0.92 * pow(expr, 1.12)
		pan = clampf((nx - 0.5) * 1.05, -0.60, 0.60)

	var voice := _find_voice_by_id(voice_id)
	var is_new := false
	if voice == null:
		if not is_th and arp_enabled and arp_latch and _arp_latch_wait_fresh:
			clear_arp_latch_voices()
		voice = _allocate_voice()
		is_new = true
		if midi_recorder != null and not voice.midi_key.is_empty():
			midi_recorder.release_source_notes(voice.midi_key)
		voice.id = voice_id
		voice.midi_key = "v_%s" % voice_id
		voice.midi_anchor = -1
		voice.color_index = _color_counter % SynthPresets.VOICE_COLORS.size()
		_color_counter += 1

	voice.active = true
	voice.held_by_drone = false
	voice.held_by_arp_latch = false
	voice.is_harp_pluck = false
	voice.is_theremin = is_th
	voice.is_midi_note = false
	voice.harp_hold_id = ""
	voice.harp_pluck_env = 0.0
	voice.harp_snap_amt = 0.0
	voice.harp_bright_amt = 0.0
	voice.harp_flt_boost = 0.0
	voice.harp_body_res = 0.0
	voice.harp_bend_semi = 0.0
	voice.harp_target_bend = 0.0
	voice.harp_vib_amt = 0.0
	if is_new or is_th:
		_touch_seq += 1
		voice.last_touch_order = _touch_seq
	voice.auto_release_timer = -1.0
	voice.stem_role = 0
	voice.norm_x = nx
	voice.norm_y = ny
	voice.target_freq = freq
	voice.target_amp = amp
	voice.target_cutoff = cutoff
	voice.target_pan = pan

	if is_new:
		if not is_th and is_smart_chord_active() and prog_step_mode == 1:
			var prog_chords := _get_active_prog_chords()
			if not prog_chords.is_empty():
				if _prog_touch_primed:
					prog_step = (prog_step + 1) % prog_chords.size()
				else:
					_prog_touch_primed = true
				var c_now: Dictionary = prog_chords[posmod(prog_step, prog_chords.size())]
				prog_chord_label = str(c_now.get("label", ""))
		_init_voice_clickfree(voice, freq, cutoff, pan, 0.0 if is_th else amp)
		note_triggered.emit(midi, clampf(amp, 0.25, 1.0), nx, ny)

	# MIDI session recording for Synth, Theremin, Chords & Chord Progressions
	if midi_recorder != null and midi_recorder.recording:
		if is_th:
			if voice.midi_anchor < 0 or absf(midi - float(voice.midi_anchor)) > MidiRecorder.PITCH_BEND_RANGE_SEMI:
				voice.midi_anchor = clampi(int(round(midi)), 0, 127)
				midi_recorder.record_source_notes(voice.midi_key, [voice.midi_anchor], maxf(amp, 0.25))
				midi_recorder.record_pitch_bend(get_effective_midi_pitch_bend_semitones())
		elif not arp_enabled:
			var notes := _compute_voice_midi_notes(voice, midi)
			midi_recorder.record_source_notes(voice.midi_key, notes, amp)

	# Instantaneous tuner readout on touch/drag (before next audio sub-block)
	var eff_bend := pow(2.0, _sm_pitch_bend / 12.0)
	var inst_freq := clampf(freq * eff_bend, 28.0, 8200.0)
	primary_freq = inst_freq
	primary_note = SynthPresets.midi_to_note_name(SynthPresets.freq_to_midi(inst_freq))
	primary_volume = clampf(amp, 0.0, 1.0)
	active_voice_count = maxi(active_voice_count, 1)


func trigger_midi_note(voice_id: String, raw_midi: int, velocity_norm: float) -> void:
	ensure_audio_started()
	var clamped_raw := clampi(raw_midi, 0, 127)
	var vel := clampf(velocity_norm, 0.05, 1.0)
	var shifted_midi := float(clamped_raw + octave * 12)
	var midi := SynthPresets.snap_midi_to_scale(shifted_midi, scale_mode, root_semitone)
	var freq := SynthPresets.midi_to_freq(midi)

	var base := SynthPresets.BASE_MIDI + float(octave) * 12.0 + float(posmod(root_semitone, 12))
	var nx := clampf((midi - base) / SynthPresets.SPAN_SEMITONES, 0.02, 0.98)
	var ny := clampf(1.0 - vel * 0.86, 0.08, 0.92)

	# Velocity sensitivity maps MIDI velocity to voice gain and filter brightness
	var amp := clampf(0.16 + 0.84 * vel, 0.12, 1.0)
	var cutoff := clampf(0.14 + 0.84 * pow(vel, 0.95), 0.10, 0.98)
	var pan := clampf((float(clamped_raw) - 60.0) / 36.0 * 0.55, -0.58, 0.58)

	var had_active := active_voice_count > 0
	var voice := _find_voice_by_id(voice_id)
	var is_new := false
	if voice == null:
		if arp_enabled and arp_latch and _arp_latch_wait_fresh:
			clear_arp_latch_voices()
		voice = _allocate_voice()
		is_new = true
		if midi_recorder != null and not voice.midi_key.is_empty():
			midi_recorder.release_source_notes(voice.midi_key)
		voice.id = voice_id
		voice.midi_key = "ext_%s" % voice_id
		voice.midi_anchor = clampi(int(round(midi)), 0, 127)
		voice.color_index = posmod(clamped_raw, SynthPresets.VOICE_COLORS.size())
	else:
		is_new = true  # Re-articulate Note On cleanly

	voice.active = true
	voice.held_by_drone = false
	voice.held_by_arp_latch = false
	voice.is_harp_pluck = false
	voice.is_theremin = false
	voice.is_midi_note = true
	voice.raw_midi_note = clamped_raw
	voice.harp_hold_id = ""
	voice.harp_pluck_env = 0.0
	voice.harp_snap_amt = 0.0
	voice.harp_bright_amt = 0.0
	voice.harp_flt_boost = 0.0
	voice.harp_body_res = 0.0
	voice.harp_bend_semi = 0.0
	voice.harp_target_bend = 0.0
	voice.harp_vib_amt = 0.0
	_touch_seq += 1
	voice.last_touch_order = _touch_seq
	voice.auto_release_timer = -1.0
	voice.stem_role = 1 if midi <= 48.0 else 0
	voice.norm_x = nx
	voice.norm_y = ny
	voice.target_freq = freq
	voice.target_amp = amp
	voice.target_cutoff = cutoff
	voice.target_pan = pan

	if is_new:
		if is_smart_chord_active() and prog_step_mode == 1:
			var prog_chords := _get_active_prog_chords()
			if not prog_chords.is_empty():
				if _prog_touch_primed:
					prog_step = (prog_step + 1) % prog_chords.size()
				else:
					_prog_touch_primed = true
				var c_now: Dictionary = prog_chords[posmod(prog_step, prog_chords.size())]
				prog_chord_label = str(c_now.get("label", ""))
		var start_freq := freq
		if had_active and glide_amount > 0.05 and _last_midi_freq > 20.0:
			start_freq = _last_midi_freq
		_init_voice_clickfree(voice, start_freq, cutoff, pan, amp)
		voice.target_freq = freq
		_last_midi_freq = freq
		report_touch_velocity(vel)
		note_triggered.emit(midi, vel, nx, ny)

	if midi_recorder != null and midi_recorder.recording and not arp_enabled:
		var notes := _compute_voice_midi_notes(voice, midi)
		midi_recorder.retrigger_source_notes(voice.midi_key, notes, vel)

	var eff_bend := pow(2.0, (_sm_pitch_bend + midi_pitch_bend) / 12.0)
	var inst_freq := clampf(freq * eff_bend, 28.0, 8200.0)
	primary_freq = inst_freq
	primary_note = SynthPresets.midi_to_note_name(SynthPresets.freq_to_midi(inst_freq))
	primary_volume = clampf(amp, 0.0, 1.0)
	active_voice_count = maxi(active_voice_count, 1)


func release_midi_note(voice_id: String, force_direct: bool = false) -> void:
	if force_direct:
		release_voice_direct(voice_id)
	else:
		release_voice(voice_id)


func release_all_midi_voices() -> void:
	for v in _voices:
		if v.is_midi_note or v.held_by_arp_latch:
			if midi_recorder != null and not v.midi_key.is_empty():
				midi_recorder.release_source_notes(v.midi_key)
			v.active = false
			v.held_by_drone = false
			v.held_by_arp_latch = false
			v.is_midi_note = false
			v.env_stage = 3
			v.id = ""
			v.midi_key = ""
			v.midi_anchor = -1
	_arp_latch_wait_fresh = false
	_last_midi_freq = 0.0


func trigger_chord_memory_notes(source_id: String, midis: Array[float], velocity: float = 0.85, strum_ms: float = 0.0) -> void:
	ensure_audio_started()
	release_chord_memory_source(source_id)
	var vel := clampf(velocity, 0.12, 1.0)
	var strum_sec := clampf(strum_ms, 0.0, 90.0) * 0.001
	var count := mini(midis.size(), 6)
	var midi_ints: Array[int] = []
	for i in range(count):
		var m := clampf(midis[i], 24.0, 108.0)
		midi_ints.append(clampi(int(round(m)), 0, 127))
		var v_id := "cm_%s_%d" % [source_id, i]
		var human_vel := clampf(vel * (1.0 - float(i) * 0.035), 0.15, 1.0)
		var delay_s := strum_sec * float(i)
		if delay_s <= 0.001:
			_fire_chord_memory_voice(v_id, m, human_vel, i, count)
		else:
			if _chord_strum_queue.size() >= 32:
				_chord_strum_queue.pop_front()
			_chord_strum_queue.append({
				"delay": delay_s,
				"source_id": source_id,
				"voice_id": v_id,
				"midi": m,
				"vel": human_vel,
				"idx": i,
				"count": count,
			})
	if midi_recorder != null and midi_recorder.recording and not arp_enabled and not midi_ints.is_empty():
		midi_recorder.retrigger_source_notes("cm_%s" % source_id, midi_ints, vel)


func _fire_chord_memory_voice(voice_id: String, midi: float, vel: float, idx: int, total: int) -> void:
	var freq := SynthPresets.midi_to_freq(midi)
	var base := SynthPresets.BASE_MIDI + float(octave) * 12.0 + float(posmod(root_semitone, 12))
	var nx := clampf((midi - base) / SynthPresets.SPAN_SEMITONES, 0.04, 0.96)
	var ny := clampf(1.0 - vel * 0.82, 0.10, 0.90)
	var spread := (float(idx) / maxf(float(total - 1), 1.0) - 0.5) * 0.72 if total > 1 else 0.0
	var amp := clampf(0.18 + 0.76 * vel, 0.14, 0.96)
	var cutoff := clampf(0.20 + 0.72 * vel, 0.12, 0.96)

	var voice := _find_voice_by_id(voice_id)
	if voice == null:
		voice = _allocate_voice()
		voice.id = voice_id
		voice.midi_key = ""
		voice.color_index = (idx + _color_counter) % SynthPresets.VOICE_COLORS.size()
	voice.active = true
	voice.held_by_drone = false
	voice.held_by_arp_latch = false
	voice.is_harp_pluck = false
	voice.is_theremin = false
	voice.is_midi_note = true
	voice.raw_midi_note = clampi(int(round(midi)) - octave * 12, 0, 127)
	voice.auto_release_timer = -1.0
	voice.stem_role = 1 if midi <= 48.0 else 2
	_touch_seq += 1
	voice.last_touch_order = _touch_seq
	voice.norm_x = nx
	voice.norm_y = ny
	voice.target_freq = freq
	voice.target_amp = amp
	voice.target_cutoff = cutoff
	voice.target_pan = clampf(spread, -0.60, 0.60)
	_init_voice_clickfree(voice, freq, cutoff, voice.target_pan, amp)
	note_triggered.emit(midi, vel, nx, ny)
	if idx == 0:
		primary_freq = freq
		primary_note = SynthPresets.midi_to_note_name(midi)
		primary_volume = clampf(amp, 0.0, 1.0)
	active_voice_count = maxi(active_voice_count, 1)


func release_chord_memory_source(source_id: String) -> void:
	var prefix := "cm_%s_" % source_id
	for i in range(_chord_strum_queue.size() - 1, -1, -1):
		if str(_chord_strum_queue[i].get("source_id", "")) == source_id:
			_chord_strum_queue.remove_at(i)
	for v in _voices:
		if v.id.begins_with(prefix):
			v.active = false
			v.held_by_drone = false
			v.held_by_arp_latch = false
			v.is_midi_note = false
			v.env_stage = 3
			v.id = ""
			v.midi_key = ""
			v.midi_anchor = -1
	if midi_recorder != null:
		midi_recorder.release_source_notes("cm_%s" % source_id)


func trigger_timed_midi_note(midi: float, velocity: float = 0.85, duration_ms: float = 450.0, voice_prefix: String = "llm") -> void:
	ensure_audio_started()
	_llm_voice_seq += 1
	var v_id := "%s_%d" % [voice_prefix, _llm_voice_seq]
	var clamped_m := clampf(midi, 24.0, 108.0)
	var vel := clampf(velocity, 0.10, 1.0)
	var freq := SynthPresets.midi_to_freq(clamped_m)
	var base := SynthPresets.BASE_MIDI + float(octave) * 12.0 + float(posmod(root_semitone, 12))
	var nx := clampf((clamped_m - base) / SynthPresets.SPAN_SEMITONES, 0.04, 0.96)
	var ny := clampf(1.0 - vel * 0.82, 0.10, 0.90)
	var amp := clampf(0.20 + 0.78 * vel, 0.14, 0.98)
	var cutoff := clampf(0.18 + 0.76 * vel, 0.12, 0.96)
	var pan := clampf((nx - 0.5) * 0.85, -0.55, 0.55)

	var voice := _allocate_voice()
	voice.id = v_id
	voice.midi_key = ""
	voice.color_index = _llm_voice_seq % SynthPresets.VOICE_COLORS.size()
	voice.active = true
	voice.held_by_drone = false
	voice.held_by_arp_latch = false
	voice.is_harp_pluck = false
	voice.is_theremin = false
	voice.is_midi_note = false
	voice.auto_release_timer = clampf(duration_ms * 0.001, 0.04, 12.0)
	voice.stem_role = 1 if clamped_m <= 48.0 else 0
	_touch_seq += 1
	voice.last_touch_order = _touch_seq
	voice.norm_x = nx
	voice.norm_y = ny
	voice.target_freq = freq
	voice.target_amp = amp
	voice.target_cutoff = cutoff
	voice.target_pan = pan
	_init_voice_clickfree(voice, freq, cutoff, pan, amp)
	note_triggered.emit(clamped_m, vel, nx, ny)
	primary_freq = freq
	primary_note = SynthPresets.midi_to_note_name(clamped_m)
	primary_volume = clampf(amp, 0.0, 1.0)
	active_voice_count = maxi(active_voice_count, 1)


func _init_voice_clickfree(voice: SynthVoice, freq: float, cutoff: float, pan: float, init_smooth_amp: float) -> void:
	# If stealing an audible voice, capture its last output sample into a ~6ms declick decay tail
	# so the old voice fades cleanly to zero while the new note attacks smoothly from 0.0!
	if voice.env_val >= 0.0005 or voice.current_amp >= 0.0005 or voice.steal_env >= 0.0005:
		voice.steal_l = clampf(voice.steal_l * voice.steal_env + voice.last_out_l, -0.85, 0.85)
		voice.steal_r = clampf(voice.steal_r * voice.steal_env + voice.last_out_r, -0.85, 0.85)
		voice.steal_env = 1.0
	voice.env_stage = 1
	voice.env_val = 0.0
	voice.current_amp = 0.0
	voice.current_freq = freq
	voice.current_cutoff = cutoff
	voice.current_pan = pan
	var p_ang := (pan * 0.5 + 0.5) * 1.5707963
	voice.pan_l = cos(p_ang) * 1.38
	voice.pan_r = sin(p_ang) * 1.38
	voice.prev_pan_l = voice.pan_l
	voice.prev_pan_r = voice.pan_r
	voice.smooth_target_amp = init_smooth_amp
	voice.lad_s1 = 0.0
	voice.lad_s2 = 0.0
	voice.lad_s3 = 0.0
	voice.lad_s4 = 0.0
	voice.lad_inited = false


func trigger_harp_pluck(base_midi: float, norm_x: float, norm_y: float, velocity: float = 1.0, beam_color_idx: int = -1, pluck_brightness: float = 0.5, hold_pointer_id: String = "") -> void:
	ensure_audio_started()
	var nx := clampf(norm_x, 0.0, 1.0)
	var ny := clampf(norm_y, 0.0, 1.0)
	var vel := clampf(velocity, 0.22, 1.25)
	var bright := clampf(pluck_brightness, 0.0, 1.0)
	var seq := SynthPresets.get_harp_arp_notes(base_midi, scale_mode, arp_mode, arp_octaves, arp_enabled, root_semitone)
	if seq.is_empty():
		seq = [base_midi]

	var shared_bpm := beat_engine.bpm if beat_engine != null else 118.0
	var arp_div: float = SynthPresets.ARP_RATE_DIVS[clampi(arp_rate, 0, SynthPresets.ARP_RATE_DIVS.size() - 1)]
	var step_sec := clampf((60.0 / maxf(shared_bpm, 60.0)) / maxf(arp_div, 2.0), 0.045, 0.20)
	if arp_mode == SynthPresets.ArpMode.CHORD_STAB:
		step_sec = 0.018

	var hold_dur := maxf(step_sec * 0.92, minf(env_attack * 1.05 + 0.14 + vel * 0.12, 0.42))
	if drone_hold:
		hold_dur = maxf(hold_dur, 0.52)
	if not hold_pointer_id.is_empty():
		hold_dur = -1.0  # Sustained while finger holds/slides on beam

	# Trigger the plucked beam's root note immediately
	_trigger_single_harp_note(seq[0], nx, ny, hold_dur, vel, beam_color_idx, bright, hold_pointer_id)

	# Schedule the arpeggiated follow-up cascade notes
	for k in range(1, seq.size()):
		if _harp_arp_queue.size() >= 24:
			_harp_arp_queue.pop_front()
		var decay_vel := vel * pow(0.84, float(k))
		var note_dur := maxf(step_sec * 0.90, 0.12) * (1.15 if k == seq.size() - 1 else 0.85)
		_harp_arp_queue.append({
			"delay": step_sec * float(k),
			"midi": seq[k],
			"norm_x": clampf(nx + float(k) * 0.035, 0.0, 1.0),
			"norm_y": ny,
			"dur": note_dur,
			"vel": decay_vel,
			"color_idx": beam_color_idx,
			"bright": clampf(bright * 0.85 + 0.10, 0.0, 1.0),
		})


func _trigger_single_harp_note(midi: float, norm_x: float, norm_y: float, duration: float, velocity: float, beam_color_idx: int, pluck_brightness: float = 0.5, hold_pointer_id: String = "") -> void:
	var nx := clampf(norm_x, 0.0, 1.0)
	var ny := clampf(norm_y, 0.0, 1.0)
	var vel := clampf(velocity, 0.20, 1.25)
	var vel_norm := clampf((vel - 0.25) / 0.95, 0.0, 1.0)
	var bright := clampf(pluck_brightness, 0.0, 1.0)
	var freq := SynthPresets.midi_to_freq(midi)
	var expr := clampf(1.0 - ny, 0.14, 1.0)
	var amp := clampf((0.24 + 0.76 * pow(expr, 0.72)) * clampf(vel, 0.25, 1.12), 0.14, 1.0)
	# Velocity + pluck position drive filter brightness and harmonic richness
	var cutoff := clampf(0.14 + 0.62 * pow(expr, 0.92) + vel_norm * 0.20 + bright * 0.10, 0.08, 0.98)
	# Left-to-right stereo panning spread across the laser harp beams
	var pan := clampf((nx - 0.5) * 1.48, -0.78, 0.78)

	# Release any previous voice held by this same pointer before allocating
	if not hold_pointer_id.is_empty():
		release_harp_hold(hold_pointer_id, 0.0)

	var voice := _allocate_voice()
	if midi_recorder != null and not voice.midi_key.is_empty():
		midi_recorder.release_source_notes(voice.midi_key)
	_harp_voice_seq += 1
	_touch_seq += 1
	voice.id = "harp_%d" % _harp_voice_seq
	voice.midi_key = voice.id
	voice.midi_anchor = clampi(int(round(midi)), 0, 127)
	voice.color_index = beam_color_idx if beam_color_idx >= 0 else (_color_counter % SynthPresets.VOICE_COLORS.size())
	_color_counter += 1

	voice.active = true
	voice.held_by_drone = false
	voice.is_harp_pluck = true
	voice.is_theremin = false
	voice.stem_role = 0
	voice.harp_hold_id = hold_pointer_id
	voice.last_touch_order = _touch_seq
	voice.auto_release_timer = -1.0 if duration < 0.0 else maxf(duration, 0.05)
	voice.norm_x = nx
	voice.norm_y = ny
	voice.target_freq = freq
	voice.target_amp = amp
	voice.target_cutoff = cutoff
	voice.target_pan = pan

	# Velocity-mapped plucked-string transient snap, harmonic overtone brightness & filter envelope depth
	voice.harp_pluck_env = 1.0
	var decay_ms := lerpf(0.115, 0.048, vel_norm)  # Crisp fast snap on fast strums, softer bloom on gentle plucks
	voice.harp_pluck_decay_c = exp(-1.0 / maxf(decay_ms * SAMPLE_RATE, 32.0))
	voice.harp_snap_amt = clampf(0.06 + vel_norm * 0.34 + bright * 0.14, 0.04, 0.52)
	voice.harp_bright_amt = clampf(0.14 + vel_norm * 0.42 + bright * 0.32, 0.10, 0.88)
	voice.harp_flt_boost = clampf(0.10 + vel_norm * 0.34 + bright * 0.12, 0.08, 0.52)
	voice.harp_body_res = clampf(0.16 + (1.0 - bright) * 0.22 + vel_norm * 0.12, 0.12, 0.48)
	voice.harp_bend_semi = 0.0
	voice.harp_target_bend = 0.0
	voice.harp_vib_amt = 0.0
	voice.harp_vib_phase = 0.0
	voice.harp_noise_state = int(0x13579BDF ^ (_harp_voice_seq * 2654435761)) & 0x7FFFFFFF

	_init_voice_clickfree(voice, freq, cutoff, pan, amp)
	note_triggered.emit(midi, clampf(vel, 0.25, 1.15), nx, ny)

	if midi_recorder != null and midi_recorder.recording:
		midi_recorder.record_source_notes(voice.midi_key, [voice.midi_anchor], amp)

	var eff_bend := pow(2.0, _sm_pitch_bend / 12.0)
	var inst_freq := clampf(freq * eff_bend, 28.0, 8200.0)
	primary_freq = inst_freq
	primary_note = SynthPresets.midi_to_note_name(SynthPresets.freq_to_midi(inst_freq))
	active_voice_count = maxi(active_voice_count, 1)


func update_harp_hold(pointer_id: String, norm_y: float, bend_semi: float, vib_amt: float) -> void:
	if pointer_id.is_empty():
		return
	var ny := clampf(norm_y, 0.0, 1.0)
	var expr := clampf(1.0 - ny, 0.14, 1.0)
	var bend := clampf(bend_semi, -1.5, 1.5)
	var vib := clampf(vib_amt, 0.0, 0.45)
	for v in _voices:
		if v.active and v.is_harp_pluck and v.harp_hold_id == pointer_id:
			v.norm_y = ny
			v.target_cutoff = clampf(0.16 + 0.78 * pow(expr, 0.90), 0.10, 0.98)
			v.target_amp = clampf(0.28 + 0.68 * pow(expr, 0.72), 0.18, 0.98)
			v.harp_target_bend = bend
			v.harp_vib_amt = vib
			return


func release_harp_hold(pointer_id: String, release_snap: float = 0.0) -> void:
	if pointer_id.is_empty():
		return
	for v in _voices:
		if v.is_harp_pluck and v.harp_hold_id == pointer_id:
			v.harp_hold_id = ""
			v.harp_target_bend = 0.0
			v.harp_vib_amt = 0.0
			if release_snap > 0.08 and v.active:
				# Releasing a pulled string gives a tactile snap-back transient + natural ring-out
				v.harp_pluck_env = maxf(v.harp_pluck_env, clampf(release_snap * 0.75, 0.20, 0.85))
				v.auto_release_timer = clampf(0.18 + release_snap * 0.24, 0.18, 0.42)
			elif v.active:
				v.auto_release_timer = 0.14 if not drone_hold else 0.45


func trigger_sequencer_note(midi: float, velocity: float = 0.85, duration: float = 0.14, color_idx: int = -1, stem_role_hint: int = -1) -> void:
	ensure_audio_started()
	var base := SynthPresets.BASE_MIDI + float(octave) * 12.0
	var nx := clampf((midi - base) / SynthPresets.SPAN_SEMITONES, 0.0, 1.0)
	var vel := clampf(velocity, 0.20, 1.0)
	var ny := clampf(1.0 - vel * 0.82, 0.08, 0.92)
	var freq := SynthPresets.midi_to_freq(midi)
	var amp := clampf(0.24 + 0.72 * vel, 0.16, 0.96)
	var cutoff := clampf(0.18 + 0.76 * vel, 0.10, 0.96)
	var pan := clampf((nx - 0.5) * 0.90, -0.52, 0.52)

	var voice := _allocate_voice()
	if midi_recorder != null and not voice.midi_key.is_empty():
		midi_recorder.release_source_notes(voice.midi_key)
	_seq_voice_seq += 1
	_touch_seq += 1
	voice.id = "seq_%d" % _seq_voice_seq
	voice.midi_key = voice.id
	voice.midi_anchor = clampi(int(round(midi)), 0, 127)
	voice.color_index = color_idx if color_idx >= 0 else (_color_counter % SynthPresets.VOICE_COLORS.size())
	_color_counter += 1

	voice.active = true
	voice.held_by_drone = false
	voice.is_harp_pluck = true   # Auto-releases cleanly on auto_release_timer and bypasses arp
	voice.is_theremin = false
	voice.stem_role = stem_role_hint if stem_role_hint >= 0 else (1 if midi <= 45.0 else 0)
	voice.last_touch_order = _touch_seq
	voice.auto_release_timer = maxf(duration, 0.045)
	voice.norm_x = nx
	voice.norm_y = ny
	voice.target_freq = freq
	voice.target_amp = amp
	voice.target_cutoff = cutoff
	voice.target_pan = pan
	_init_voice_clickfree(voice, freq, cutoff, pan, amp)
	note_triggered.emit(midi, vel, nx, ny)
	primary_freq = clampf(freq * pow(2.0, (_sm_pitch_bend + _sm_lfo_pitch_semi) / 12.0), 28.0, 8200.0)
	primary_note = SynthPresets.midi_to_note_name(SynthPresets.freq_to_midi(primary_freq))

	if midi_recorder != null and midi_recorder.recording:
		midi_recorder.record_source_notes(voice.midi_key, [voice.midi_anchor], amp)


func trigger_pad_note(voice_id: String, midi: float, velocity: float = 0.78, pan_override: float = 0.0, color_idx: int = -1) -> void:
	ensure_audio_started()
	var base := SynthPresets.BASE_MIDI + float(octave) * 12.0
	var nx := clampf((midi - base) / SynthPresets.SPAN_SEMITONES, 0.0, 1.0)
	var vel := clampf(velocity, 0.20, 1.0)
	var ny := clampf(1.0 - vel * 0.78, 0.10, 0.90)
	var freq := SynthPresets.midi_to_freq(midi)
	var amp := clampf(0.24 + 0.68 * vel, 0.16, 0.92)
	var cutoff := clampf(0.24 + 0.68 * vel, 0.14, 0.94)
	var pan := clampf(pan_override, -0.62, 0.62)

	var voice := _find_voice_by_id(voice_id)
	var is_new := false
	if voice == null:
		voice = _allocate_voice()
		is_new = true
		if midi_recorder != null and not voice.midi_key.is_empty():
			midi_recorder.release_source_notes(voice.midi_key)
		voice.id = voice_id
		voice.midi_key = "lp_%s" % voice_id
		voice.color_index = color_idx if color_idx >= 0 else (_color_counter % SynthPresets.VOICE_COLORS.size())
		_color_counter += 1

	_touch_seq += 1
	voice.midi_anchor = clampi(int(round(midi)), 0, 127)
	voice.active = true
	voice.held_by_drone = false
	voice.is_harp_pluck = true   # Bypasses global chord/arp stack so custom pad chord rings pure
	voice.is_theremin = false
	voice.stem_role = 2
	voice.last_touch_order = _touch_seq
	voice.auto_release_timer = -1.0  # Sustained until release_voice_direct(voice_id)
	voice.norm_x = nx
	voice.norm_y = ny
	voice.target_freq = freq
	voice.target_amp = amp
	voice.target_cutoff = cutoff
	voice.target_pan = pan
	if is_new:
		_init_voice_clickfree(voice, freq, cutoff, pan, amp)
		note_triggered.emit(midi, vel, nx, ny)
	primary_freq = clampf(freq * pow(2.0, (_sm_pitch_bend + _sm_lfo_pitch_semi) / 12.0), 28.0, 8200.0)
	primary_note = SynthPresets.midi_to_note_name(SynthPresets.freq_to_midi(primary_freq))

	if midi_recorder != null and midi_recorder.recording:
		midi_recorder.record_source_notes(voice.midi_key, [voice.midi_anchor], amp)


func clear_harp_queue() -> void:
	_harp_arp_queue.clear()


func release_voice(voice_id: String) -> void:
	var voice := _find_voice_by_id(voice_id)
	if voice == null:
		return
	if arp_enabled and arp_latch and not voice.is_harp_pluck and not voice.is_theremin:
		voice.held_by_arp_latch = true
		voice.active = false
		voice.id = "arplatch_%d" % _color_counter
		_color_counter += 1
		var any_physical := false
		for ov in _voices:
			if ov.active and not ov.is_harp_pluck and not ov.is_theremin:
				any_physical = true
				break
		if not any_physical:
			_arp_latch_wait_fresh = true
	elif drone_hold:
		voice.held_by_drone = true
		voice.active = false
		voice.id = "drone_%d" % _color_counter
		_color_counter += 1
	else:
		if midi_recorder != null and not voice.midi_key.is_empty():
			midi_recorder.release_source_notes(voice.midi_key)
		voice.active = false
		voice.held_by_drone = false
		voice.held_by_arp_latch = false
		voice.env_stage = 3
		voice.id = ""
		voice.midi_key = ""
		voice.midi_anchor = -1


func release_voice_direct(voice_id: String) -> void:
	var voice := _find_voice_by_id(voice_id)
	if voice == null:
		return
	if midi_recorder != null and not voice.midi_key.is_empty():
		midi_recorder.release_source_notes(voice.midi_key)
	voice.active = false
	voice.held_by_drone = false
	voice.held_by_arp_latch = false
	voice.env_stage = 3
	voice.id = ""
	voice.midi_key = ""
	voice.midi_anchor = -1


func get_visual_voices() -> Array[Dictionary]:
	var cur_frame := Engine.get_process_frames()
	if cur_frame == _visual_voices_frame:
		return _visual_voices_out
	_visual_voices_frame = cur_frame
	_visual_voices_out.clear()
	var pool_idx := 0
	var colors_n := SynthPresets.VOICE_COLORS.size()
	for v in _voices:
		if v.active or v.held_by_drone or v.held_by_arp_latch or v.current_amp > 0.02:
			var disp_freq := v.current_freq
			if is_smart_chord_active() and not (v.is_harp_pluck or v.is_theremin):
				disp_freq = clampf(disp_freq * _sm_prog_root_mult, 28.0, 8200.0)
			var midi := SynthPresets.freq_to_midi(disp_freq)
			var d: Dictionary = _visual_voices_pool[pool_idx]
			pool_idx += 1
			d["id"] = v.id
			d["norm_x"] = v.norm_x
			d["norm_y"] = v.norm_y
			d["amp"] = v.current_amp
			d["vol"] = v.smooth_target_amp
			d["freq"] = disp_freq
			d["note"] = SynthPresets.midi_to_note_name(midi)
			d["drone"] = v.held_by_drone
			d["active"] = v.active
			d["harp"] = v.is_harp_pluck
			d["theremin"] = v.is_theremin
			d["color"] = SynthPresets.VOICE_COLORS[v.color_index % colors_n]
			_visual_voices_out.append(d)
	return _visual_voices_out


func _find_voice_by_id(voice_id: String) -> SynthVoice:
	if voice_id.is_empty():
		return null
	for v in _voices:
		if v.id == voice_id:
			return v
	return null


func _allocate_voice() -> SynthVoice:
	for v in _voices:
		if not v.active and not v.held_by_drone and v.env_val < 0.001:
			return v
	var best: SynthVoice = null
	for v in _voices:
		if not v.active and not v.held_by_drone:
			if best == null or v.env_val < best.env_val:
				best = v
	if best != null:
		return best
	for v in _voices:
		if v.is_harp_pluck and v.auto_release_timer > 0.0:
			if best == null or v.auto_release_timer < best.auto_release_timer:
				best = v
	if best != null:
		return best
	for v in _voices:
		if v.held_by_drone:
			if best == null or v.env_val < best.env_val:
				best = v
	if best != null:
		return best
	# Steal oldest active voice (LRU) instead of repeatedly stealing voice 0
	for v in _voices:
		if best == null or v.last_touch_order < best.last_touch_order:
			best = v
	return best if best != null else _voices[0]


func _update_bus_fx(dt: float) -> void:
	var rp: Dictionary = SynthPresets.get_reverb_preset(reverb_preset)
	var target_pd := float(rp.get("predelay_msec", 32.0))
	if absf(target_pd - _rev_predelay_target) > 0.5:
		_rev_predelay_target = target_pd
		if absf(_rev_predelay_target - _rev_predelay_current) > 0.5 and _rev_switch_phase == 0:
			_rev_switch_phase = 1

	var lerp_a := 1.0 - exp(-dt * 12.0)
	var lerp_rev := 1.0 - exp(-dt * 8.5)
	var rev_en_target := 1.0 if reverb_enabled else 0.0
	var tgt_rev_room := clampf(reverb_room_size, 0.0, 1.0)
	var tgt_rev_damp := clampf(reverb_damping, 0.0, 1.0)
	var tgt_rev_width := clampf(reverb_stereo_width, 0.0, 2.0)
	var tgt_rev_spread := float(rp.get("spread", 0.92))
	var tgt_rev_hipass := float(rp.get("hipass", 0.14))
	var base_wet_scale := float(rp.get("wet_scale", 0.56))
	if reverb_preset == SynthPresets.ReverbPreset.OFF:
		base_wet_scale = 0.56
	var tgt_rev_dry_duck := float(rp.get("dry_duck", 0.18))
	var tgt_rev_chorus_boost := float(rp.get("chorus_boost", 0.0)) * rev_en_target
	var tgt_rev_echo_fb_bias := float(rp.get("echo_fb_bias", 0.0)) * rev_en_target
	var eff_rev_base := reverb_mix
	var eff_chorus_base := chorus_mix
	var eff_det_base := detune

	var pm_on := preset_morph_active and not _pm_a.is_empty() and not _pm_b.is_empty()
	var pm_b := _sm_pm_blend if pm_on else 0.0
	if pm_b > 0.001:
		var mt := _sm_pm_t
		var my := _sm_pm_y
		rev_en_target = lerpf(rev_en_target, lerpf(float(_pm_a["reverb_enabled"]), float(_pm_b["reverb_enabled"]), mt), pm_b)
		tgt_rev_room = lerpf(tgt_rev_room, lerpf(float(_pm_a["reverb_room_size"]), float(_pm_b["reverb_room_size"]), mt), pm_b)
		tgt_rev_damp = lerpf(tgt_rev_damp, lerpf(float(_pm_a["reverb_damping"]), float(_pm_b["reverb_damping"]), mt), pm_b)
		tgt_rev_width = lerpf(tgt_rev_width, lerpf(float(_pm_a["reverb_stereo_width"]), float(_pm_b["reverb_stereo_width"]), mt), pm_b)
		tgt_rev_spread = lerpf(tgt_rev_spread, lerpf(float(_pm_a["rev_spread"]), float(_pm_b["rev_spread"]), mt), pm_b)
		tgt_rev_hipass = lerpf(tgt_rev_hipass, lerpf(float(_pm_a["rev_hipass"]), float(_pm_b["rev_hipass"]), mt), pm_b)
		base_wet_scale = lerpf(base_wet_scale, lerpf(float(_pm_a["rev_wet_scale"]), float(_pm_b["rev_wet_scale"]), mt), pm_b)
		tgt_rev_dry_duck = lerpf(tgt_rev_dry_duck, lerpf(float(_pm_a["rev_dry_duck"]), float(_pm_b["rev_dry_duck"]), mt), pm_b)
		tgt_rev_chorus_boost = lerpf(tgt_rev_chorus_boost, lerpf(float(_pm_a["rev_chorus_boost"]), float(_pm_b["rev_chorus_boost"]), mt), pm_b)
		tgt_rev_echo_fb_bias = lerpf(tgt_rev_echo_fb_bias, lerpf(float(_pm_a["rev_echo_fb_bias"]), float(_pm_b["rev_echo_fb_bias"]), mt), pm_b)
		eff_rev_base = lerpf(eff_rev_base, lerpf(float(_pm_a["reverb_mix"]), float(_pm_b["reverb_mix"]), mt), pm_b)
		eff_chorus_base = lerpf(eff_chorus_base, lerpf(float(_pm_a["chorus_mix"]), float(_pm_b["chorus_mix"]), mt), pm_b)
		eff_det_base = lerpf(eff_det_base, lerpf(float(_pm_a["detune"]), float(_pm_b["detune"]), mt), pm_b)
		if preset_morph_y_target == MorphYTarget.REVERB_DEPTH:
			eff_rev_base = lerpf(eff_rev_base, my, pm_b * 0.85)
			if my > 0.05:
				rev_en_target = maxf(rev_en_target, pm_b)
		elif preset_morph_y_target == MorphYTarget.UNISON_DETUNE:
			eff_det_base = lerpf(eff_det_base, my, pm_b * 0.85)

	_sm_rev_enabled = lerpf(_sm_rev_enabled, rev_en_target, lerp_a)
	_sm_rev_room_size = lerpf(_sm_rev_room_size, tgt_rev_room, lerp_rev)
	_sm_rev_damping = lerpf(_sm_rev_damping, tgt_rev_damp, lerp_rev)
	_sm_rev_stereo_width = lerpf(_sm_rev_stereo_width, tgt_rev_width, lerp_rev)
	_sm_rev_spread = lerpf(_sm_rev_spread, tgt_rev_spread, lerp_rev)
	_sm_rev_hipass = lerpf(_sm_rev_hipass, tgt_rev_hipass, lerp_rev)
	_sm_rev_predelay_fb = lerpf(_sm_rev_predelay_fb, float(rp.get("predelay_feedback", 0.16)), lerp_rev)
	_sm_rev_wet_scale = lerpf(_sm_rev_wet_scale, base_wet_scale, lerp_rev)
	_sm_rev_dry_duck = lerpf(_sm_rev_dry_duck, tgt_rev_dry_duck, lerp_rev)
	_sm_rev_chorus_boost = lerpf(_sm_rev_chorus_boost, tgt_rev_chorus_boost, lerp_rev)
	_sm_rev_delay_tone = lerpf(_sm_rev_delay_tone, float(rp.get("delay_tone", 0.42)), lerp_rev)
	_sm_rev_echo_fb_bias = lerpf(_sm_rev_echo_fb_bias, tgt_rev_echo_fb_bias, lerp_rev)

	# Click-free predelay tap transition: gently dip wet to near-silence -> snap tap -> swell back
	if _rev_switch_phase == 1:
		_rev_switch_dip = maxf(0.004, _rev_switch_dip - dt * 18.0)
		if _rev_switch_dip <= 0.006:
			_rev_predelay_current = _rev_predelay_target
			if _bus_reverb != null:
				_bus_reverb.predelay_msec = _rev_predelay_current
				_last_bus_rev_pdms = _rev_predelay_current
			_rev_switch_phase = 2
	elif _rev_switch_phase == 2:
		_rev_switch_dip = minf(1.0, _rev_switch_dip + dt * 5.5)
		if _rev_switch_dip >= 0.998:
			_rev_switch_dip = 1.0
			_rev_switch_phase = 0

	var rear_depth_rev := maxf(-_sm_spatial_z, 0.0) * 0.24
	if pm_b <= 0.001:
		var xy_rev := _get_xy_param_norm(XyParam.REVERB_DEPTH)
		if xy_rev >= 0.0:
			eff_rev_base = lerpf(eff_rev_base, xy_rev, xy_weight)
		var xy_det := _get_xy_param_norm(XyParam.UNISON_DETUNE)
		if xy_det >= 0.0:
			eff_det_base = lerpf(eff_det_base, xy_det, xy_weight)
	var target_chorus := clampf(eff_chorus_base + _sm_rev_chorus_boost + _macro_space_env * 0.42 + eff_det_base * 0.18, 0.0, 1.0)
	var target_reverb := clampf(eff_rev_base + rear_depth_rev + _macro_space_env * 0.48 + _macro_riser_env * 0.22 + maxf(mod_echo_offset, 0.0) * 0.45, 0.0, 1.0)
	_sm_chorus = lerpf(_sm_chorus, target_chorus, lerp_a)
	_sm_reverb = lerpf(_sm_reverb, target_reverb, lerp_a)

	# Only mutate native C++ AudioEffect params when delta exceeds deadband (avoids Freeverb comb zipper clicks!)
	if _bus_chorus != null:
		var cw := _sm_chorus * 0.50
		if absf(cw - _last_bus_chorus_wet) > 0.005:
			_last_bus_chorus_wet = cw
			_bus_chorus.wet = cw
			_bus_chorus.dry = 1.0 - _sm_chorus * 0.14
	if _bus_reverb != null:
		if _last_bus_rev_pdms < 0.0:
			_bus_reverb.predelay_msec = _rev_predelay_current
			_last_bus_rev_pdms = _rev_predelay_current

		var eff_room := clampf(_sm_rev_room_size + _macro_space_env * 0.08, 0.0, 1.0)
		if absf(eff_room - _last_bus_rev_room) > 0.008:
			_last_bus_rev_room = eff_room
			_bus_reverb.room_size = eff_room

		var eff_damp := clampf(_sm_rev_damping - _macro_space_env * 0.10, 0.02, 1.0)
		if absf(eff_damp - _last_bus_rev_damp) > 0.008:
			_last_bus_rev_damp = eff_damp
			_bus_reverb.damping = eff_damp

		# 0% width -> 0.0 mono tail; 100% -> 0.72 natural wide; 140%..200% -> 1.0 ultra-wide spread
		var eff_spread := clampf(_sm_rev_stereo_width * 0.72 + _macro_space_env * 0.08, 0.0, 1.0)
		if absf(eff_spread - _last_bus_rev_spread) > 0.008:
			_last_bus_rev_spread = eff_spread
			_bus_reverb.spread = eff_spread

		var eff_hipass := clampf(_sm_rev_hipass, 0.0, 1.0)
		if absf(eff_hipass - _last_bus_rev_hipass) > 0.008:
			_last_bus_rev_hipass = eff_hipass
			_bus_reverb.hipass = eff_hipass

		var eff_pdfb := clampf(_sm_rev_predelay_fb + _macro_space_env * 0.14, 0.0, 0.92)
		if absf(eff_pdfb - _last_bus_rev_pdfb) > 0.008:
			_last_bus_rev_pdfb = eff_pdfb
			_bus_reverb.predelay_feedback = eff_pdfb

		var rev_gate := _sm_reverb * _sm_rev_enabled * _rev_switch_dip
		var rw := clampf(rev_gate * _sm_rev_wet_scale, 0.0, 0.92)
		if absf(rw - _last_bus_reverb_wet) > 0.003:
			_last_bus_reverb_wet = rw
			_bus_reverb.wet = rw
			_bus_reverb.dry = clampf(1.0 - rev_gate * _sm_rev_dry_duck, 0.48, 1.0)

	# Ultra-wide (>100%) M/S spatial spread on the Synth reverb bus (zero delay-tap clicks)
	if _bus_stereo_enhance != null:
		var extra_w := maxf(_sm_rev_stereo_width - 1.0, 0.0) * clampf(_sm_reverb * _sm_rev_enabled, 0.0, 1.0)
		var target_pull := clampf(1.0 + extra_w * 0.48, 1.0, 1.48)
		if absf(target_pull - _last_bus_stereo_pull) > 0.005:
			_last_bus_stereo_pull = target_pull
			_bus_stereo_enhance.pan_pullout = target_pull


func is_smart_chord_active() -> bool:
	return smart_chord_enabled and chord_prog_index > 0


func set_smart_chord_enabled(enable: bool) -> void:
	smart_chord_enabled = enable
	if enable and chord_prog_index <= 0:
		chord_prog_index = clampi(_last_chord_prog_index, 1, SynthPresets.CHORD_PROGRESSIONS.size() - 1)
	_prog_touch_primed = false
	_prog_time_accum = 0.0
	_refresh_prog_label()
	_sync_midi_for_held_voices()


func set_chord_progression(idx: int) -> void:
	var clamped := clampi(idx, 0, SynthPresets.CHORD_PROGRESSIONS.size() - 1)
	chord_prog_index = clamped
	if clamped > 0:
		_last_chord_prog_index = clamped
		smart_chord_enabled = true
	else:
		smart_chord_enabled = false
	prog_step = 0
	_prog_time_accum = 0.0
	_prog_touch_primed = false
	_refresh_prog_label()
	_sync_midi_for_held_voices()


func generate_next_progression() -> void:
	if chord_prog_index <= 0:
		chord_prog_index = clampi(_last_chord_prog_index, 1, SynthPresets.CHORD_PROGRESSIONS.size() - 1)
	smart_chord_enabled = true
	prog_variation += 1
	prog_step = 0
	_prog_time_accum = 0.0
	_prog_touch_primed = false
	_refresh_prog_label()
	_sync_midi_for_held_voices()


func set_prog_step_mode(mode: int) -> void:
	prog_step_mode = 1 if mode == 1 else 0
	_prog_time_accum = 0.0
	_prog_touch_primed = false


func _get_active_prog_chords() -> Array:
	if not is_smart_chord_active():
		return []
	return SynthPresets.get_chord_progression_variation(chord_prog_index, prog_variation)


func _refresh_prog_label() -> void:
	var chords := _get_active_prog_chords()
	if chords.is_empty():
		prog_chord_label = ""
		return
	var cur_c: Dictionary = chords[posmod(prog_step, chords.size())]
	prog_chord_label = str(cur_c.get("label", ""))


func get_prog_chord_labels() -> Array[String]:
	var out: Array[String] = []
	var chords := _get_active_prog_chords()
	for c in chords:
		out.append(str((c as Dictionary).get("label", "")))
	return out


func _get_active_prog_chord() -> Dictionary:
	var chords := _get_active_prog_chords()
	if chords.is_empty():
		return {}
	return chords[posmod(prog_step, chords.size())] as Dictionary


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_macro_riser_env = lerpf(_macro_riser_env, 1.0 if macro_riser else 0.0, clampf(dt * 3.2, 0.0, 1.0))
	_macro_drop_env = lerpf(_macro_drop_env, 1.0 if macro_drop else 0.0, clampf(dt * 8.0, 0.0, 1.0))
	_macro_space_env = lerpf(_macro_space_env, 1.0 if macro_space else 0.0, clampf(dt * 3.8, 0.0, 1.0))

	# Smoothly decay generative touch velocity toward warm baseline & evolve generative chord progression
	_gen_vel_target = lerpf(_gen_vel_target, 0.16, clampf(dt * 1.15, 0.0, 1.0))
	gen_touch_velocity = lerpf(gen_touch_velocity, _gen_vel_target, clampf(dt * 6.0, 0.0, 1.0))

	if arp_enabled and arp_mode == SynthPresets.ArpMode.GENERATIVE:
		if beat_engine != null and beat_engine.playing:
			_gen_bar_step = int(beat_engine.total_steps_elapsed / BeatEngine.STEP_COUNT)
		else:
			var gen_bpm := beat_engine.bpm if beat_engine != null else 118.0
			var gen_bar_sec := (60.0 / maxf(gen_bpm, 60.0)) * 4.0
			_gen_bar_accum += dt
			if _gen_bar_accum >= gen_bar_sec:
				_gen_bar_accum = fmod(_gen_bar_accum, gen_bar_sec)
				_gen_bar_step = (_gen_bar_step + 1) % 64
		var q_vel := int(round(gen_touch_velocity * 10.0))
		var q_tx := int(round((mod_tilt_x + 1.0) * 5.0))
		var q_ty := int(round((mod_tilt_y + 1.0) * 5.0))
		var g_key := (scale_mode * 100000) + (_gen_bar_step * 1000) + (q_vel * 100) + (q_tx * 10) + q_ty
		if g_key != _gen_cache_key or _gen_active_chord.is_empty():
			_gen_cache_key = g_key
			_gen_active_chord = SynthPresets.build_generative_chord(scale_mode, _gen_bar_step, gen_touch_velocity, mod_tilt_x, mod_tilt_y)
			gen_chord_label = str(_gen_active_chord.get("label", "Cm"))
	else:
		_gen_bar_accum = 0.0
		_gen_cache_key = -1

	# Advance Smart Chord Progression clock (BAR SYNC vs ON TOUCH)
	if is_smart_chord_active():
		var chords := _get_active_prog_chords()
		if not chords.is_empty():
			if prog_step_mode == 0:
				if beat_engine != null and beat_engine.playing:
					prog_step = posmod(int(beat_engine.total_steps_elapsed / BeatEngine.STEP_COUNT), chords.size())
				else:
					var shared_bpm := beat_engine.bpm if beat_engine != null else 118.0
					var bar_sec := (60.0 / maxf(shared_bpm, 60.0)) * 4.0
					_prog_time_accum += dt
					if _prog_time_accum >= bar_sec:
						_prog_time_accum = fmod(_prog_time_accum, bar_sec)
						prog_step = (prog_step + 1) % chords.size()
			var cur_c: Dictionary = chords[posmod(prog_step, chords.size())]
			prog_chord_label = str(cur_c.get("label", ""))
		else:
			prog_chord_label = ""
	else:
		prog_step = 0
		_prog_time_accum = 0.0
		_prog_touch_primed = false
		prog_chord_label = ""

	if prog_step != _last_prog_step_midi:
		_last_prog_step_midi = prog_step
		_sync_midi_for_held_voices()

	# Advance scheduled Laser Harp arpeggio cascade notes
	if not _harp_arp_queue.is_empty():
		var idx := _harp_arp_queue.size() - 1
		while idx >= 0:
			var item: Dictionary = _harp_arp_queue[idx]
			var rem: float = float(item["delay"]) - dt
			if rem <= 0.0:
				_trigger_single_harp_note(
					float(item["midi"]),
					float(item["norm_x"]),
					float(item["norm_y"]),
					float(item["dur"]),
					float(item["vel"]),
					int(item["color_idx"]),
					float(item.get("bright", 0.5))
				)
				_harp_arp_queue.remove_at(idx)
			else:
				item["delay"] = rem
			idx -= 1

	# Advance scheduled Chord Memory strummed voices
	if not _chord_strum_queue.is_empty():
		var s_idx := _chord_strum_queue.size() - 1
		while s_idx >= 0:
			var s_item: Dictionary = _chord_strum_queue[s_idx]
			var s_rem: float = float(s_item["delay"]) - dt
			if s_rem <= 0.0:
				_fire_chord_memory_voice(
					str(s_item["voice_id"]),
					float(s_item["midi"]),
					float(s_item["vel"]),
					int(s_item["idx"]),
					int(s_item["count"])
				)
				_chord_strum_queue.remove_at(s_idx)
			else:
				s_item["delay"] = s_rem
			s_idx -= 1

	_update_bus_fx(dt)

	if _playback == null:
		if _player != null and _player.playing:
			_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _playback == null:
			return

	var skips := _playback.get_skips()
	if skips > _last_skips:
		_last_skips = skips
		_target_lead_sec = minf(_target_lead_sec + 0.025, MAX_LEAD_SEC)

	var frames_available := _playback.get_frames_available()
	if frames_available <= 0:
		return
	if frames_available > _buffer_capacity:
		_buffer_capacity = frames_available

	var target_lead_frames := int(SAMPLE_RATE * _target_lead_sec)
	var queued_frames := maxi(_buffer_capacity - frames_available, 0)
	var needed := target_lead_frames - queued_frames
	if needed <= 0:
		return

	var to_fill := mini(frames_available, mini(needed, MAX_FILL_PER_FRAME))
	_fill_audio_chunked(to_fill)


func _fill_audio_chunked(total_frames: int) -> void:
	var remaining := total_frames
	while remaining > 0:
		var chunk := mini(remaining, SUB_BLOCK_SIZE)
		_fill_audio_buffer(chunk)
		remaining -= chunk


func _compute_arp_pattern_index(total_steps: int) -> int:
	var n := maxi(total_steps, 1)
	var eff_idx := 0
	match arp_mode:
		SynthPresets.ArpMode.UP, SynthPresets.ArpMode.ORDER:
			_arp_seq_idx = (_arp_seq_idx + 1) % n
			eff_idx = _arp_seq_idx
		SynthPresets.ArpMode.DOWN:
			_arp_seq_idx = posmod(_arp_seq_idx - 1, n)
			eff_idx = _arp_seq_idx
		SynthPresets.ArpMode.UP_DOWN:
			if n <= 1:
				_arp_seq_idx = 0
			else:
				_arp_seq_idx += _arp_dir
				if _arp_seq_idx >= n - 1:
					_arp_seq_idx = n - 1
					_arp_dir = -1
				elif _arp_seq_idx <= 0:
					_arp_seq_idx = 0
					_arp_dir = 1
			eff_idx = _arp_seq_idx
		SynthPresets.ArpMode.RANDOM:
			_arp_rng_seed = (_arp_rng_seed * 1664525 + 1013904223) & 0x7FFFFFFF
			_arp_seq_idx = _arp_rng_seed % n
			eff_idx = _arp_seq_idx
		SynthPresets.ArpMode.CONVERGENT:
			# Outside-in alternating from lowest & highest notes toward center: 0, N-1, 1, N-2, ...
			_arp_seq_idx = (_arp_seq_idx + 1) % n
			if (_arp_seq_idx & 1) == 0:
				eff_idx = _arp_seq_idx >> 1
			else:
				eff_idx = (n - 1) - (_arp_seq_idx >> 1)
		SynthPresets.ArpMode.DIVERGENT:
			# Inside-out radiating from center notes toward lowest & highest: mid, mid+1, mid-1, ...
			_arp_seq_idx = (_arp_seq_idx + 1) % n
			var mid := (n - 1) >> 1
			var d_off := (_arp_seq_idx + 1) >> 1
			eff_idx = clampi(mid + d_off if (_arp_seq_idx & 1) == 1 else mid - d_off, 0, n - 1)
		SynthPresets.ArpMode.CHORD_STAB:
			_arp_seq_idx = (_arp_seq_idx + 1) % maxi(arp_octaves, 1)
			eff_idx = _arp_seq_idx
		_:
			_arp_seq_idx = (_arp_seq_idx + 1) % n
			eff_idx = _arp_seq_idx
	return clampi(eff_idx, 0, n - 1)


func _advance_arp_step(chord_semis: Array[float]) -> void:
	_arp_step_parity = 1 - _arp_step_parity
	var r_len := 16 if arp_rhythm_length >= 16 else 8
	arp_rhythm_step = posmod(_arp_rhythm_cursor, r_len)
	_arp_rhythm_cursor = (_arp_rhythm_cursor + 1) % 64
	var r_state := int(arp_rhythm_steps[arp_rhythm_step]) if arp_rhythm_step < arp_rhythm_steps.size() else 1

	# REST step: silence gate & release MIDI note without advancing pitch contour
	if r_state == 0:
		_arp_step_rest = true
		_arp_step_tie = false
		_gen_tie_step = false
		_arp_step_accent = 1.0
		if _arp_midi_gate_open and midi_recorder != null:
			midi_recorder.release_source_notes("arp")
			_arp_midi_gate_open = false
		return

	# TIE step: sustain previous note seamlessly across step boundary
	if r_state == 3:
		_arp_step_rest = false
		_arp_step_tie = true
		_gen_tie_step = false
		return

	_arp_step_rest = false
	_arp_step_tie = false
	_gen_tie_step = false
	var is_accent := (r_state == 2)
	_arp_step_accent = 1.24 if is_accent else 1.0

	# Multi-note held chord pool (e.g. holding a chord on a live MIDI keyboard or multi-touch):
	# Arpeggiate directly through the exact held notes across octaves!
	if _arp_pool_count >= 2 and arp_mode != SynthPresets.ArpMode.CHORD_STAB:
		var pool_n := _arp_pool_count
		# Zero-allocation in-place insertion sort on small held note pool (<= MAX_VOICES)
		var sort_by_order := (arp_mode == SynthPresets.ArpMode.ORDER)
		for i in range(1, pool_n):
			var key_m := _arp_pool_midis[i]
			var key_o := _arp_pool_orders[i]
			var j := i - 1
			while j >= 0:
				var cmp := (_arp_pool_orders[j] > key_o) if sort_by_order else (_arp_pool_midis[j] > key_m)
				if not cmp:
					break
				_arp_pool_midis[j + 1] = _arp_pool_midis[j]
				_arp_pool_orders[j + 1] = _arp_pool_orders[j]
				j -= 1
			_arp_pool_midis[j + 1] = key_m
			_arp_pool_orders[j + 1] = key_o

		var total_pool_steps := maxi(pool_n * arp_octaves, 1)
		var p_idx := 0
		if arp_mode == SynthPresets.ArpMode.GENERATIVE:
			_gen_step_counter += 1
			_arp_rng_seed = (_arp_rng_seed * 1664525 + 1013904223) & 0x7FFFFFFF
			var rv := float(_arp_rng_seed & 0xFFFF) / 65535.0
			var step_inc := 1 if rv < 0.65 else (2 if rv < 0.85 else -1)
			_arp_seq_idx = posmod(_arp_seq_idx + step_inc, total_pool_steps)
			p_idx = _arp_seq_idx
		else:
			p_idx = _compute_arp_pattern_index(total_pool_steps)

		arp_step_visual = p_idx
		var note_i := p_idx % pool_n
		var oct_i := int(p_idx / pool_n)
		var target_midi := clampf(_arp_pool_midis[note_i] + float(oct_i) * 12.0, 24.0, 115.0)
		_arp_pool_target_freq = SynthPresets.midi_to_freq(target_midi)
		_arp_current_offset_semi = 0.0
		_arp_target_pitch_mult = 1.0
		_arp_pluck_stage = 1

		if midi_recorder != null and midi_recorder.recording:
			var out_vel_p := clampf(0.84 * (1.20 if is_accent else 1.0), 0.15, 1.0)
			midi_recorder.retrigger_source_notes("arp", [clampi(int(round(target_midi)), 0, 127)], out_vel_p)
			_arp_was_active_midi = true
			_arp_midi_gate_open = true
		return

	var base_notes := chord_semis
	if base_notes.size() <= 1 and arp_mode != SynthPresets.ArpMode.CHORD_STAB:
		if scale_mode == SynthPresets.ScaleMode.PENTATONIC or scale_mode == SynthPresets.ScaleMode.BLUES:
			base_notes = [0.0, 3.0, 7.0, 10.0]
		else:
			base_notes = SynthPresets.get_chord_semitones(SynthPresets.ChordMode.TRIAD, scale_mode)

	if arp_mode == SynthPresets.ArpMode.GENERATIVE:
		_gen_step_counter += 1
		_arp_rng_seed = (_arp_rng_seed * 1664525 + 1013904223) & 0x7FFFFFFF
		var r_val := float(_arp_rng_seed & 0xFFFF) / 65535.0
		var vel := clampf(gen_touch_velocity, 0.0, 1.0)
		var tilt_bright := clampf((mod_tilt_y + 1.0) * 0.5, 0.0, 1.0)
		var gen_notes: Array[float] = []
		if not _gen_active_chord.is_empty():
			var raw_g: Array = _gen_active_chord.get("semis", [])
			for sv in raw_g:
				gen_notes.append(float(sv))
		if gen_notes.is_empty():
			gen_notes = base_notes

		# Gentle touch velocity -> warm sparse groove with occasional musical ties
		if vel < 0.28 and (_gen_step_counter % 4 == 3) and r_val < (0.55 - vel):
			_gen_tie_step = true
			arp_step_visual = _arp_seq_idx
			return

		# Melodic contour: weave through evolving chord tones + passing tones at high velocity
		var note_semi := gen_notes[0]
		var passing: Array = _gen_active_chord.get("passing", [])
		if vel > 0.56 and not passing.is_empty() and (_gen_step_counter % 4 == 2) and r_val < (vel * 0.72):
			note_semi = float(passing[_gen_step_counter % passing.size()])
			_arp_seq_idx = posmod(_arp_seq_idx + 1, gen_notes.size())
		else:
			# Musical step-wise + skip contour
			var step_inc := 1 if (r_val < 0.68) else (2 if r_val < 0.88 else -1)
			if mod_tilt_x < -0.35 and r_val < 0.55:
				step_inc = -1
			_arp_seq_idx = posmod(_arp_seq_idx + step_inc, gen_notes.size())
			note_semi = gen_notes[_arp_seq_idx]

		# Dynamic octave jumps scaled by touch velocity, tilt brightness, and arp_octaves
		var oct_jump := 0
		if arp_octaves >= 2:
			var leap_prob := clampf(0.12 + vel * 0.45 + tilt_bright * 0.22, 0.0, 0.85)
			if (_gen_step_counter % 2 == 1) and r_val < leap_prob:
				oct_jump = 1
				if arp_octaves >= 3 and vel > 0.68 and r_val < (vel * 0.45):
					oct_jump = 2

		arp_step_visual = _arp_seq_idx + oct_jump * gen_notes.size()
		_arp_current_offset_semi = note_semi + float(oct_jump) * 12.0
		_arp_target_pitch_mult = pow(2.0, _arp_current_offset_semi / 12.0)
		_arp_pluck_stage = 1

		if midi_recorder != null and midi_recorder.recording:
			var gen_root := float(_gen_active_chord.get("root", 0.0)) if not is_smart_chord_active() else 0.0
			if is_smart_chord_active():
				var pc_g := _get_active_prog_chord()
				if not pc_g.is_empty():
					gen_root = float(pc_g.get("root", 0.0))
			var arp_notes_g: Array[int] = []
			var max_vel_g := clampf((0.58 + vel * 0.40) * (1.18 if is_accent else 1.0), 0.50, 1.0)
			for v in _active_voices:
				if (v.active or v.held_by_drone or v.held_by_arp_latch) and not (v.is_harp_pluck or v.is_theremin):
					var bm_g := _get_voice_base_midi(v) + gen_root
					var mn_g := clampi(int(round(bm_g + _arp_current_offset_semi)), 0, 127)
					if not arp_notes_g.has(mn_g):
						arp_notes_g.append(mn_g)
			if not arp_notes_g.is_empty():
				midi_recorder.retrigger_source_notes("arp", arp_notes_g, max_vel_g)
				_arp_was_active_midi = true
				_arp_midi_gate_open = true
		return

	var total_steps := maxi(base_notes.size() * arp_octaves, 1)
	var eff_idx := _compute_arp_pattern_index(total_steps)

	arp_step_visual = eff_idx
	if arp_mode == SynthPresets.ArpMode.CHORD_STAB:
		_arp_current_offset_semi = float(eff_idx) * 12.0
	else:
		var note_i := eff_idx % base_notes.size()
		var oct_i := int(eff_idx / base_notes.size())
		_arp_current_offset_semi = base_notes[note_i] + float(oct_i) * 12.0
	_arp_target_pitch_mult = pow(2.0, _arp_current_offset_semi / 12.0)

	_arp_pluck_stage = 1

	# Emit MIDI step for active arpeggiated voices when MIDI recording is enabled
	if midi_recorder != null and midi_recorder.recording:
		var prog_shift := 0.0
		if is_smart_chord_active():
			var pc := _get_active_prog_chord()
			if not pc.is_empty():
				prog_shift = float(pc.get("root", 0.0))
		var arp_notes: Array[int] = []
		var max_vel := 0.65
		for v in _active_voices:
			if (v.active or v.held_by_drone or v.held_by_arp_latch) and not (v.is_harp_pluck or v.is_theremin):
				var bm := _get_voice_base_midi(v) + prog_shift
				max_vel = maxf(max_vel, v.target_amp)
				if arp_mode == SynthPresets.ArpMode.CHORD_STAB:
					for cs in chord_semis:
						var mn := clampi(int(round(bm + cs + _arp_current_offset_semi)), 0, 127)
						if not arp_notes.has(mn):
							arp_notes.append(mn)
				else:
					var mn := clampi(int(round(bm + _arp_current_offset_semi)), 0, 127)
					if not arp_notes.has(mn):
						arp_notes.append(mn)
		if not arp_notes.is_empty():
			var out_vel := clampf(max_vel * (1.22 if is_accent else 1.0), 0.15, 1.0)
			midi_recorder.retrigger_source_notes("arp", arp_notes, out_vel)
			_arp_was_active_midi = true
			_arp_midi_gate_open = true


func _fill_audio_buffer(num_frames: int) -> void:
	var inv_sr := 1.0 / SAMPLE_RATE
	var block_dt := float(num_frames) * inv_sr

	# Pre-collect only active/releasing voices to skip idle voices in the hot loop
	_active_voices.clear()
	var count_active := 0
	var top_amp := -1.0
	var top_freq := 0.0
	var top_vol := 0.0
	var best_active_v: SynthVoice = null
	var best_active_order := -1
	var best_drone_v: SynthVoice = null
	var best_drone_amp := -1.0
	var best_rel_v: SynthVoice = null
	var best_rel_amp := -1.0
	_arp_pool_count = 0
	_arp_leader_voice = null
	var leader_min_midi := 999.0
	for v in _voices:
		if v.active and v.is_harp_pluck and v.auto_release_timer > 0.0:
			v.auto_release_timer -= block_dt
			if v.auto_release_timer <= 0.0:
				if midi_recorder != null and not v.midi_key.is_empty():
					midi_recorder.release_source_notes(v.midi_key)
				v.active = false
				v.env_stage = 3
				v.id = ""
				v.midi_key = ""
				v.midi_anchor = -1
				v.auto_release_timer = -1.0
		if v.active:
			count_active += 1
			if v.last_touch_order >= best_active_order:
				best_active_order = v.last_touch_order
				best_active_v = v
			_active_voices.append(v)
		elif v.held_by_drone or v.held_by_arp_latch:
			count_active += 1
			if v.current_amp >= best_drone_amp:
				best_drone_amp = v.current_amp
				best_drone_v = v
			_active_voices.append(v)
		elif v.env_stage != 0 or v.env_val >= 0.0004:
			if v.current_amp >= best_rel_amp:
				best_rel_amp = v.current_amp
				best_rel_v = v
			_active_voices.append(v)
		else:
			v.current_amp = 0.0
			v.is_harp_pluck = false
			v.is_theremin = false
			v.is_midi_note = false
			v.held_by_arp_latch = false
			v.arp_solo_gain = 1.0

		if (v.active or v.held_by_drone or v.held_by_arp_latch) and not (v.is_harp_pluck or v.is_theremin):
			var vm := _get_voice_base_midi(v)
			if _arp_pool_count < MAX_VOICES:
				_arp_pool_midis[_arp_pool_count] = vm
				_arp_pool_orders[_arp_pool_count] = v.last_touch_order
				_arp_pool_count += 1
			if vm < leader_min_midi:
				leader_min_midi = vm
				_arp_leader_voice = v

	arp_pool_size = _arp_pool_count
	_arp_pool_active = arp_enabled and (_arp_pool_count >= 2) and (arp_mode != SynthPresets.ArpMode.CHORD_STAB) and (_arp_leader_voice != null)

	var primary_v: SynthVoice = best_active_v
	if primary_v == null:
		primary_v = best_drone_v
	if primary_v == null and count_active == 0:
		primary_v = best_rel_v

	if primary_v != null:
		top_amp = primary_v.current_amp
		top_vol = primary_v.smooth_target_amp if primary_v.is_theremin else primary_v.current_amp
		var eff_bend_m := pow(2.0, (_sm_pitch_bend + _sm_lfo_pitch_semi) / 12.0)
		var eff_arp_m := 1.0
		var eff_prog_m := 1.0
		if _arp_pool_active and _arp_leader_voice != null:
			if is_smart_chord_active():
				eff_prog_m = _sm_prog_root_mult
			top_freq = clampf(_arp_pool_smooth_freq * eff_bend_m * eff_prog_m, 28.0, 8200.0)
		else:
			if not (primary_v.is_harp_pluck or primary_v.is_theremin):
				if is_smart_chord_active():
					eff_prog_m = _sm_prog_root_mult
				if arp_enabled and count_active > 0:
					eff_arp_m = _arp_smooth_pitch_mult
			top_freq = clampf(primary_v.current_freq * eff_bend_m * eff_arp_m * eff_prog_m, 28.0, 8200.0)

	active_voice_count = count_active
	primary_freq = top_freq
	primary_volume = clampf(top_vol, 0.0, 1.0) if (count_active > 0 or top_amp > 0.01) else 0.0
	primary_note = SynthPresets.midi_to_note_name(SynthPresets.freq_to_midi(top_freq)) if top_freq > 10.0 and (count_active > 0 or top_amp > 0.03) else "---"

	if _arp_was_active_midi and (not arp_enabled or count_active == 0):
		_arp_was_active_midi = false
		_arp_midi_gate_open = false
		if midi_recorder != null:
			midi_recorder.release_source_notes("arp")

	if _push_buf.size() != num_frames:
		_push_buf.resize(num_frames)

	var vinyl_floor_active := (vinyl_enabled and vinyl_crackle > 0.004) or (_sm_vinyl_wet * _sm_vinyl_crackle > 0.004)

	# Ultra-fast idle path: when silent, echo & ER tails decayed, and vinyl crackle floor off -> push zeros!
	# (Native 48kHz AudioEffectReverb on the Synth bus still rings out naturally!)
	if _active_voices.is_empty() and _echo_tail_samples <= 0 and _er_tail_samples <= 0 and echo_level_l < 0.0004 and echo_level_r < 0.0004 and not vinyl_floor_active:
		if not _is_idle_clean:
			_delay_left.fill(0.0)
			_delay_right.fill(0.0)
			_er_buf_l.fill(0.0)
			_er_buf_r.fill(0.0)
			_er_lp_l = 0.0
			_er_lp_r = 0.0
			_er_ap_s = 0.0
			_delay_lp_l = 0.0
			_delay_lp_r = 0.0
			_delay_hp_l = 0.0
			_delay_hp_r = 0.0
			_tape_lp_l = 0.0
			_tape_lp_r = 0.0
			_tape_warm_l = 0.0
			_tape_warm_r = 0.0
			_vinyl_hiss_l = 0.0
			_vinyl_hiss_r = 0.0
			_vinyl_pop_l = 0.0
			_vinyl_pop_r = 0.0
			_sp_lp_l = 0.0
			_sp_lp_r = 0.0
			_sp_shadow_l = 0.0
			_sp_shadow_r = 0.0
			_sp_allpass_s = 0.0
			_sp_side_lp = 0.0
			_dc_x_l = 0.0
			_dc_y_l = 0.0
			_dc_x_r = 0.0
			_dc_y_r = 0.0
			_tube_lp_l = 0.0
			_tube_lp_r = 0.0
			_tube_dc_xl = 0.0
			_tube_dc_yl = 0.0
			_tube_dc_xr = 0.0
			_tube_dc_yr = 0.0
			_lim_env = 1.0
			_lim_la_l.fill(0.0)
			_lim_la_r.fill(0.0)
			_lim_la_idx = 0
			limiter_gr = 0.0
			limiter_gr_db = 0.0
			output_peak_lin = 0.0
			output_peak_db = -60.0
			output_clipping = false
			_is_idle_clean = true
		# Still advance sidechain detector & LFO matrix during synth idle so meters & LFO scopes stay live
		_advance_lfo_matrix(block_dt, -1.0)
		_advance_res_sweep(block_dt, filter_res)
		effective_filter_cutoff_live = clampf(filter_cutoff + mod_filter_offset + lfo_cutoff_mod_live + _res_sweep_cutoff_mod, 0.02, 0.98)
		effective_delay_fb_live = clampf(echo_feedback + _sm_rev_echo_fb_bias + maxf(mod_echo_offset, 0.0) * 0.20 + mod_delay_fb_offset + _macro_space_env * 0.20, 0.0, 0.84)
		effective_bitcrush_live = clampf(bitcrush + mod_bitcrush_offset, 0.0, 0.92)
		var idle_param_c := 1.0 - exp(-block_dt * 42.0)
		_sm_sc_wet += ((1.0 if sidechain_enabled else 0.0) - _sm_sc_wet) * idle_param_c
		_sm_sc_depth += (clampf(sidechain_depth, 0.0, 1.0) - _sm_sc_depth) * idle_param_c
		_sm_sc_release += (clampf(sidechain_release, 0.04, 0.75) - _sm_sc_release) * idle_param_c
		var rem_sc := num_frames
		if _sc_hold_samples > 0:
			var h_steps := mini(_sc_hold_samples, rem_sc)
			_sc_hold_samples -= h_steps
			rem_sc -= h_steps
			var atk_blk := 1.0 - exp(-float(h_steps) * inv_sr / 0.0045)
			_sc_env += (_sc_trig_level - _sc_env) * atk_blk
			if _sc_hold_samples <= 0:
				_sc_trig_level = 0.0
		if rem_sc > 0 and _sc_env > 0.0001:
			_sc_env *= exp(-float(rem_sc) * inv_sr / maxf(_sm_sc_release, 0.04))
			if _sc_env < 0.0001:
				_sc_env = 0.0
		var idle_duck := clampf(_sc_env * _sm_sc_wet * _sm_sc_depth * 0.88, 0.0, 0.88)
		sidechain_gr = clampf(idle_duck / 0.88, 0.0, 1.0)
		sidechain_gr_db = 20.0 * log(maxf(1.0 - idle_duck, 0.05)) / log(10.0) if idle_duck > 0.001 else 0.0

		_push_buf.fill(Vector2.ZERO)
		_playback.push_buffer(_push_buf)
		if stem_capture_active and stem_exporter != null:
			stem_exporter.push_synth_silence(num_frames)
		rms_level = lerpf(rms_level, 0.0, 0.25)
		output_peak_lin = lerpf(output_peak_lin, 0.0, 0.30)
		output_peak_db = -60.0 if output_peak_lin < 0.0005 else (20.0 * log(output_peak_lin) / log(10.0))
		output_clipping = false
		echo_level_l = lerpf(echo_level_l, 0.0, 0.25)
		echo_level_r = lerpf(echo_level_r, 0.0, 0.25)
		_active_wf = waveform
		_wf_xfade = 1.0
		_wf_switching = false
		if rms_level < 0.001:
			for k in range(0, SCOPE_SIZE, 4):
				scope_samples[k] *= 0.85
				scope_samples[k + 1] *= 0.85
				scope_samples[k + 2] *= 0.85
				scope_samples[k + 3] *= 0.85
		return

	_is_idle_clean = false
	if not _active_voices.is_empty():
		_echo_tail_samples = int(SAMPLE_RATE * (2.6 + echo_feedback * 2.4)) if (echo_enabled or _macro_space_env > 0.05) else int(SAMPLE_RATE * 0.25)
	else:
		_echo_tail_samples = maxi(_echo_tail_samples - num_frames, 0)

	if _mix_l.size() != num_frames:
		_mix_l.resize(num_frames)
		_mix_r.resize(num_frames)
		_blk_arp_amp.resize(num_frames)
		_blk_pitch.resize(num_frames)
		_blk_wf.resize(num_frames)
		_blk_bend.resize(num_frames)
	_mix_l.fill(0.0)
	_mix_r.fill(0.0)

	var cap_stems := stem_capture_active and stem_exporter != null
	if cap_stems:
		if _stem_lead_l.size() != num_frames:
			_stem_lead_l.resize(num_frames)
			_stem_lead_r.resize(num_frames)
			_stem_bass_l.resize(num_frames)
			_stem_bass_r.resize(num_frames)
			_stem_pad_l.resize(num_frames)
			_stem_pad_r.resize(num_frames)
		_stem_lead_l.fill(0.0)
		_stem_lead_r.fill(0.0)
		_stem_bass_l.fill(0.0)
		_stem_bass_r.fill(0.0)
		_stem_pad_l.fill(0.0)
		_stem_pad_r.fill(0.0)

	var inv_n := 1.0 / float(maxi(num_frames, 1))

	# Sub-block parameter smoothing (94Hz -> smoothly interpolated per-sample where needed)
	var param_c := 1.0 - exp(-block_dt * 42.0)
	var mode_c := 1.0 - exp(-block_dt * 65.0)
	var delay_time_c := 1.0 - exp(-block_dt * 12.0)
	var echo_env_c := 1.0 - exp(-block_dt / 0.035)
	var prog_glide_c := 1.0 - exp(-block_dt * 38.0)

	# Smooth XY Preset Morph (State A <-> State B) controls at 94Hz -> zero zipper noise
	var prev_pm_t := _sm_pm_t
	var pm_ready := preset_morph_active and not _pm_a.is_empty() and not _pm_b.is_empty()
	var pm_blend_target := 1.0 if pm_ready else 0.0
	_sm_pm_blend += (pm_blend_target - _sm_pm_blend) * param_c
	if _sm_pm_blend < 0.0005 and not pm_ready:
		_sm_pm_blend = 0.0
	_sm_pm_t += (preset_morph_t - _sm_pm_t) * param_c
	_sm_pm_y += (preset_morph_y - _sm_pm_y) * param_c

	var xy_cut := _get_xy_param_norm(XyParam.FILTER_CUTOFF)
	var xy_res := _get_xy_param_norm(XyParam.RESONANCE)
	var xy_echo := _get_xy_param_norm(XyParam.ECHO_MIX)
	var xy_width := _get_xy_param_norm(XyParam.STEREO_WIDTH)
	var xy_drive := _get_xy_param_norm(XyParam.DRIVE_WARMTH)
	var xy_lfo_r := _get_xy_param_norm(XyParam.LFO_RATE)
	var xy_pitch := _get_xy_param_norm(XyParam.PITCH_BEND)
	var xy_detune := _get_xy_param_norm(XyParam.UNISON_DETUNE)

	var base_cutoff := clampf(filter_cutoff, 0.0, 1.0)
	var base_res := filter_res
	var base_fenv := clampf(filter_env_amt, 0.0, 1.0)
	var base_sub := sub_level
	var base_drive := overdrive
	var xy_warmth_boost := 0.0
	var base_detune := detune
	var base_bitcrush := bitcrush
	var base_echo_mix := echo_mix
	var base_echo_fb := echo_feedback
	var base_delay_damp := clampf(delay_damping, 0.0, 1.0)
	var base_ping_pong := 1.0 if delay_ping_pong else 0.0
	var base_echo_en := 1.0 if echo_enabled else 0.0
	var base_vinyl_wet := 1.0 if vinyl_enabled else 0.0
	var base_vinyl_warmth := clampf(vinyl_warmth, 0.0, 1.0)
	var base_vinyl_crackle := clampf(vinyl_crackle, 0.0, 1.0)
	var base_stereo_w := clampf(stereo_width, 0.0, 2.0)
	var base_lfo_rate := lfo_rate
	var base_lfo_depth := lfo_depth
	var xy_lfo_depth_floor := 0.0
	var xy_pitch_semi := 0.0
	var target_lp_w := 1.0 if filter_mode == SynthPresets.FilterMode.LOWPASS else 0.0
	var target_bp_w := 1.0 if filter_mode == SynthPresets.FilterMode.BANDPASS else 0.0
	var target_hp_w := 1.0 if filter_mode == SynthPresets.FilterMode.HIGHPASS else 0.0
	var base_rev_room := reverb_room_size
	var base_rev_mix := reverb_mix
	var base_rev_en := 1.0 if reverb_enabled else 0.0
	var base_rev_damp := reverb_damping
	var base_rev_width := reverb_stereo_width
	var eff_attack := env_attack
	var eff_decay := env_decay
	var eff_sustain := env_sustain
	var eff_release := env_release
	var eff_glide := glide_amount

	var pm_lfo_hz_ov := -1.0
	if _sm_pm_blend > 0.001 and not _pm_a.is_empty() and not _pm_b.is_empty():
		var mt := _sm_pm_t
		var my := _sm_pm_y
		var mb := _sm_pm_blend
		var pm_cut := lerpf(float(_pm_a["filter_cutoff"]), float(_pm_b["filter_cutoff"]), mt)
		var pm_res := lerpf(float(_pm_a["filter_res"]), float(_pm_b["filter_res"]), mt)
		var pm_fenv := lerpf(float(_pm_a["filter_env"]), float(_pm_b["filter_env"]), mt)
		var pm_sub := lerpf(float(_pm_a["sub_level"]), float(_pm_b["sub_level"]), mt)
		var pm_det := lerpf(float(_pm_a["detune"]), float(_pm_b["detune"]), mt)
		var pm_drv := lerpf(float(_pm_a["overdrive"]), float(_pm_b["overdrive"]), mt)
		var pm_cr := lerpf(float(_pm_a["bitcrush"]), float(_pm_b["bitcrush"]), mt)
		var pm_vwet := lerpf(float(_pm_a["vinyl_wet"]), float(_pm_b["vinyl_wet"]), mt)
		var pm_vwarm := lerpf(float(_pm_a["vinyl_warmth"]), float(_pm_b["vinyl_warmth"]), mt)
		var pm_vcrk := lerpf(float(_pm_a["vinyl_crackle"]), float(_pm_b["vinyl_crackle"]), mt)
		var pm_emix := lerpf(float(_pm_a["echo_mix"]), float(_pm_b["echo_mix"]), mt)
		var pm_efb := lerpf(float(_pm_a["echo_feedback"]), float(_pm_b["echo_feedback"]), mt)
		var pm_edmp := lerpf(float(_pm_a["delay_damping"]), float(_pm_b["delay_damping"]), mt)
		var pm_epp := lerpf(float(_pm_a["delay_ping_pong"]), float(_pm_b["delay_ping_pong"]), mt)
		var pm_een := lerpf(float(_pm_a["echo_enabled"]), float(_pm_b["echo_enabled"]), mt)
		var pm_ld := lerpf(float(_pm_a["lfo_depth"]), float(_pm_b["lfo_depth"]), mt)
		var pm_lr := lerpf(float(_pm_a["lfo_rate"]), float(_pm_b["lfo_rate"]), mt)
		var pm_rroom := lerpf(float(_pm_a["reverb_room_size"]), float(_pm_b["reverb_room_size"]), mt)
		var pm_rmix := lerpf(float(_pm_a["reverb_mix"]), float(_pm_b["reverb_mix"]), mt)
		var pm_ren := lerpf(float(_pm_a["reverb_enabled"]), float(_pm_b["reverb_enabled"]), mt)
		var pm_rdamp := lerpf(float(_pm_a["reverb_damping"]), float(_pm_b["reverb_damping"]), mt)
		var pm_rwidth := lerpf(float(_pm_a["reverb_stereo_width"]), float(_pm_b["reverb_stereo_width"]), mt)
		var pm_sw := clampf(pm_rwidth, 0.2, 2.0)

		var fm_a := int(_pm_a["filter_mode"])
		var fm_b := int(_pm_b["filter_mode"])
		var pm_lp := lerpf(1.0 if fm_a == SynthPresets.FilterMode.LOWPASS else 0.0, 1.0 if fm_b == SynthPresets.FilterMode.LOWPASS else 0.0, mt)
		var pm_bp := lerpf(1.0 if fm_a == SynthPresets.FilterMode.BANDPASS else 0.0, 1.0 if fm_b == SynthPresets.FilterMode.BANDPASS else 0.0, mt)
		var pm_hp := lerpf(1.0 if fm_a == SynthPresets.FilterMode.HIGHPASS else 0.0, 1.0 if fm_b == SynthPresets.FilterMode.HIGHPASS else 0.0, mt)

		# Apply Y-axis expression / macro cleanly on top of the A<->B morphed state
		match preset_morph_y_target:
			MorphYTarget.BRIGHTNESS:
				# Centered at Y=0.5 (neutral preset cutoff), Y=1 brightens, Y=0 darkens
				pm_cut = clampf(pm_cut + (my - 0.5) * 0.72, 0.02, 0.98)
			MorphYTarget.RESONANCE:
				pm_res = lerpf(pm_res, my * 0.94, 0.85)
			MorphYTarget.REVERB_DEPTH:
				pm_rmix = lerpf(pm_rmix, my, 0.85)
				if my > 0.05:
					pm_ren = maxf(pm_ren, 1.0)
			MorphYTarget.ECHO_MIX:
				pm_emix = lerpf(pm_emix, my, 0.85)
				if my > 0.05:
					pm_een = maxf(pm_een, 1.0)
			MorphYTarget.DRIVE_WARMTH:
				pm_drv = lerpf(pm_drv, my, 0.85)
				xy_warmth_boost = my * 0.42 * mb
			MorphYTarget.STEREO_WIDTH:
				pm_sw = lerpf(pm_sw, my * 2.0, 0.85)
			MorphYTarget.LFO_RATE:
				var y_rate := 0.5 * pow(32.0, my)
				pm_lr = lerpf(pm_lr, y_rate, 0.85)
				pm_lfo_hz_ov = y_rate
				xy_lfo_depth_floor = 0.28 * mb
			MorphYTarget.UNISON_DETUNE:
				pm_det = lerpf(pm_det, my, 0.85)

		base_cutoff = lerpf(base_cutoff, pm_cut, mb)
		base_res = lerpf(base_res, pm_res, mb)
		base_fenv = lerpf(base_fenv, pm_fenv, mb)
		base_sub = lerpf(base_sub, pm_sub, mb)
		base_detune = lerpf(base_detune, pm_det, mb)
		base_drive = lerpf(base_drive, pm_drv, mb)
		base_bitcrush = lerpf(base_bitcrush, pm_cr, mb)
		base_vinyl_wet = lerpf(base_vinyl_wet, pm_vwet, mb)
		base_vinyl_warmth = lerpf(base_vinyl_warmth, pm_vwarm, mb)
		base_vinyl_crackle = lerpf(base_vinyl_crackle, pm_vcrk, mb)
		base_echo_mix = lerpf(base_echo_mix, pm_emix, mb)
		base_echo_fb = lerpf(base_echo_fb, pm_efb, mb)
		base_delay_damp = lerpf(base_delay_damp, pm_edmp, mb)
		base_ping_pong = lerpf(base_ping_pong, pm_epp, mb)
		base_echo_en = lerpf(base_echo_en, pm_een, mb)
		base_lfo_depth = lerpf(base_lfo_depth, pm_ld, mb)
		base_lfo_rate = lerpf(base_lfo_rate, pm_lr, mb)
		base_stereo_w = lerpf(base_stereo_w, pm_sw, mb)
		target_lp_w = lerpf(target_lp_w, pm_lp, mb)
		target_bp_w = lerpf(target_bp_w, pm_bp, mb)
		target_hp_w = lerpf(target_hp_w, pm_hp, mb)
		base_rev_room = lerpf(base_rev_room, pm_rroom, mb)
		base_rev_mix = lerpf(base_rev_mix, pm_rmix, mb)
		base_rev_en = lerpf(base_rev_en, pm_ren, mb)
		base_rev_damp = lerpf(base_rev_damp, pm_rdamp, mb)
		base_rev_width = lerpf(base_rev_width, pm_rwidth, mb)
		eff_attack = lerpf(eff_attack, lerpf(float(_pm_a["attack"]), float(_pm_b["attack"]), mt), mb)
		eff_decay = lerpf(eff_decay, lerpf(float(_pm_a["decay"]), float(_pm_b["decay"]), mt), mb)
		eff_sustain = lerpf(eff_sustain, lerpf(float(_pm_a["sustain"]), float(_pm_b["sustain"]), mt), mb)
		eff_release = lerpf(eff_release, lerpf(float(_pm_a["release"]), float(_pm_b["release"]), mt), mb)
		eff_glide = lerpf(eff_glide, lerpf(float(_pm_a["glide"]), float(_pm_b["glide"]), mt), mb)
	else:
		if xy_cut >= 0.0:
			base_cutoff = lerpf(base_cutoff, clampf(xy_cut, 0.02, 0.98), xy_weight)
		if xy_res >= 0.0:
			base_res = lerpf(base_res, xy_res * 0.94, xy_weight)
		if xy_drive >= 0.0:
			base_drive = lerpf(base_drive, xy_drive, xy_weight)
			xy_warmth_boost = xy_drive * 0.45 * xy_weight
		if xy_detune >= 0.0:
			base_detune = lerpf(base_detune, xy_detune, xy_weight)
		if xy_echo >= 0.0:
			base_echo_mix = lerpf(base_echo_mix, xy_echo, xy_weight)
		if xy_width >= 0.0:
			base_stereo_w = lerpf(base_stereo_w, xy_width * 2.0, xy_weight)
		if xy_lfo_r >= 0.0:
			var mapped_rate := 0.5 * pow(32.0, xy_lfo_r)
			base_lfo_rate = lerpf(base_lfo_rate, mapped_rate, xy_weight)
			xy_lfo_depth_floor = 0.34 * xy_weight
		if xy_pitch >= 0.0:
			xy_pitch_semi = xy_norm_to_pitch_bend_semi(xy_pitch) * xy_weight

	var target_lfo_depth := clampf(maxf(base_lfo_depth, xy_lfo_depth_floor) + mod_wobble_offset + midi_mod_wheel * 0.45 + _macro_riser_env * 0.35, 0.0, 1.0)
	var target_pitch_bend := mod_pitch_bend + midi_pitch_bend + xy_pitch_semi + (_macro_riser_env * 12.0 - _macro_drop_env * 12.0)
	var sc_filter_dip := _sc_env * _sm_sc_wet * _sm_sc_depth * 0.09
	var target_filter_off := mod_filter_offset + (_macro_riser_env * 0.35 - _macro_drop_env * 0.22) - sc_filter_dip
	var target_drive := clampf(base_drive + _macro_drop_env * 0.45, 0.0, 1.0)
	var target_sub := clampf(base_sub + _macro_drop_env * 0.48, 0.0, 1.0)
	var target_bitcrush := clampf(base_bitcrush + mod_bitcrush_offset, 0.0, 0.92)
	var target_echo_mix := clampf(base_echo_mix + mod_echo_offset + _macro_space_env * 0.32, 0.0, 1.0)
	var target_delay_samples := clampf(get_effective_delay_seconds() * SAMPLE_RATE, 960.0, float(MAX_DELAY_SAMPLES - 8))
	var target_delay_fb := clampf(base_echo_fb + _sm_rev_echo_fb_bias + maxf(mod_echo_offset, 0.0) * 0.20 + mod_delay_fb_offset + _macro_space_env * 0.20, 0.0, 0.84)
	var target_delay_damp := clampf(base_delay_damp, 0.0, 1.0)
	var target_ping_pong := clampf(base_ping_pong, 0.0, 1.0)
	var echo_env_target := clampf(maxf(base_echo_en, 1.0 if (_macro_space_env > 0.1 or (xy_echo >= 0.0 and xy_echo > 0.03 and xy_weight > 0.05)) else 0.0), 0.0, 1.0)
	var target_vinyl_wet := clampf(maxf(base_vinyl_wet, 1.0 if xy_warmth_boost > 0.02 else 0.0), 0.0, 1.0)
	var target_vinyl_warmth := clampf(maxf(base_vinyl_warmth, xy_warmth_boost), 0.0, 1.0)
	var target_poly_scale := 1.0 / sqrt(maxf(float(maxi(_active_voices.size(), 1)), 1.0))

	var prev_pitch_bend := _sm_pitch_bend
	var prev_wow_semi := _sm_wow_semi
	var prev_bitcrush := _sm_bitcrush
	var prev_drive_gain := 1.0 + _sm_drive * 3.8
	var prev_drive_comp := (1.0 / tanh(prev_drive_gain)) * (1.0 - _sm_drive * 0.14)
	var prev_echo_wet := _echo_wet_env
	var prev_echo_mix := _sm_echo_mix * 0.54
	var prev_echo_fb := _sm_echo_fb
	var prev_delay_damp := _sm_delay_damp
	var prev_ping_pong := _sm_ping_pong
	var prev_delay_samp := _smooth_delay_samples
	var prev_master_vol := _sm_master_vol * 0.88
	var prev_sc_amt := _sm_sc_wet * _sm_sc_depth * 0.86
	var prev_poly_gain := 0.33 * _sm_poly_scale
	var prev_prog_root := _sm_prog_root_mult
	var prev_vinyl_warmth := _sm_vinyl_wet * _sm_vinyl_warmth
	var prev_vinyl_crackle := _sm_vinyl_wet * _sm_vinyl_crackle
	var prev_lp_w := _sm_lp_w
	var prev_bp_w := _sm_bp_w
	var prev_hp_w := _sm_hp_w
	var prev_sp_x := _sm_spatial_x
	var prev_sp_z := _sm_spatial_z
	var prev_sp_w := _sm_stereo_width
	var prev_in_gain := _sm_in_gain
	var prev_tube_drive := _sm_tube_drive
	var prev_lim_wet := _sm_lim_wet
	var prev_lim_ceil := _sm_lim_ceil
	var prev_er_wet := _sm_er_wet
	var prev_er_scale := _sm_er_scale
	var prev_er_damp := _sm_er_damp
	var prev_er_width := _sm_er_width

	_sm_pitch_bend += (target_pitch_bend - _sm_pitch_bend) * param_c
	_sm_filter_offset += (target_filter_off - _sm_filter_offset) * param_c
	_sm_filter_cutoff += (base_cutoff - _sm_filter_cutoff) * param_c
	_sm_filter_env += (base_fenv - _sm_filter_env) * param_c
	var target_vibrato := clampf(mod_vibrato + midi_mod_wheel * 0.85, 0.0, 1.0)
	_sm_vibrato += (target_vibrato - _sm_vibrato) * param_c
	_sm_lfo_depth += (target_lfo_depth - _sm_lfo_depth) * param_c
	_sm_lfo_rate += (base_lfo_rate - _sm_lfo_rate) * param_c
	var swept_res := _advance_res_sweep(block_dt, base_res)
	_sm_res += (swept_res - _sm_res) * param_c
	_sm_drive += (target_drive - _sm_drive) * param_c
	_sm_sub += (target_sub - _sm_sub) * param_c
	_sm_detune += (base_detune - _sm_detune) * param_c
	_sm_bitcrush += (target_bitcrush - _sm_bitcrush) * param_c
	_sm_vinyl_wet += (target_vinyl_wet - _sm_vinyl_wet) * param_c
	_sm_vinyl_warmth += (target_vinyl_warmth - _sm_vinyl_warmth) * param_c
	_sm_vinyl_crackle += (base_vinyl_crackle - _sm_vinyl_crackle) * param_c
	_sm_echo_mix += (target_echo_mix - _sm_echo_mix) * param_c
	_sm_echo_fb += (target_delay_fb - _sm_echo_fb) * param_c
	_sm_delay_damp += (target_delay_damp - _sm_delay_damp) * param_c
	_sm_ping_pong += (target_ping_pong - _sm_ping_pong) * mode_c
	_sm_master_vol += (master_volume - _sm_master_vol) * param_c
	_sm_spatial_x += (clampf(spatial_x, -1.0, 1.0) - _sm_spatial_x) * param_c
	_sm_spatial_z += (clampf(spatial_z, -1.0, 1.0) - _sm_spatial_z) * param_c
	_sm_stereo_width += (base_stereo_w - _sm_stereo_width) * param_c
	_sm_lp_w += (target_lp_w - _sm_lp_w) * mode_c
	_sm_bp_w += (target_bp_w - _sm_bp_w) * mode_c
	_sm_hp_w += (target_hp_w - _sm_hp_w) * mode_c
	_sm_sc_wet += ((1.0 if sidechain_enabled else 0.0) - _sm_sc_wet) * param_c
	_sm_sc_depth += (clampf(sidechain_depth, 0.0, 1.0) - _sm_sc_depth) * param_c
	_sm_sc_release += (clampf(sidechain_release, 0.04, 0.75) - _sm_sc_release) * param_c
	_sm_poly_scale += (target_poly_scale - _sm_poly_scale) * param_c
	_smooth_delay_samples += (target_delay_samples - _smooth_delay_samples) * delay_time_c
	_echo_wet_env += (echo_env_target - _echo_wet_env) * echo_env_c
	var target_in_gain := db_to_linear(clampf(master_input_gain_db, -12.0, 12.0))
	var target_tube_drive := clampf(master_tube_drive, 0.0, 1.0)
	var target_lim_wet := 1.0 if master_limiter_enabled else 0.0
	var target_lim_ceil := db_to_linear(clampf(master_ceiling_db, -6.0, -0.1))
	_sm_in_gain += (target_in_gain - _sm_in_gain) * param_c
	_sm_tube_drive += (target_tube_drive - _sm_tube_drive) * param_c
	_sm_lim_wet += (target_lim_wet - _sm_lim_wet) * param_c
	_sm_lim_ceil += (target_lim_ceil - _sm_lim_ceil) * param_c
	var target_er_room := clampf(base_rev_room + _macro_space_env * 0.08, 0.0, 1.0)
	var target_er_wet := clampf(base_rev_mix + _macro_space_env * 0.30, 0.0, 1.0) * (0.18 + 0.18 * target_er_room) * clampf(base_rev_en, 0.0, 1.0)
	var target_er_scale := lerpf(0.26, 1.0, target_er_room)
	var target_er_damp := clampf(base_rev_damp - _macro_space_env * 0.10, 0.0, 1.0)
	var target_er_width := clampf(base_rev_width, 0.0, 2.0)
	_sm_er_wet += (target_er_wet - _sm_er_wet) * param_c
	_sm_er_scale += (target_er_scale - _sm_er_scale) * delay_time_c
	_sm_er_damp += (target_er_damp - _sm_er_damp) * param_c
	_sm_er_width += (target_er_width - _sm_er_width) * param_c
	if not _active_voices.is_empty() and _sm_er_wet > 0.003:
		_er_tail_samples = maxi(_er_tail_samples, 2200)
	elif _er_tail_samples > 0:
		_er_tail_samples = maxi(_er_tail_samples - num_frames, 0)
	var eff_sc_amt := _sm_sc_wet * _sm_sc_depth * 0.86
	effective_delay_fb_live = _sm_echo_fb
	effective_bitcrush_live = _sm_bitcrush

	# Advance LFO matrix, legacy wobble LFO, vibrato & analog tape wow/flutter smoothly over the 10.6ms sub-block
	var prev_lfo_pitch_semi := _sm_lfo_pitch_semi
	var xy_lfo_hz_ov := pm_lfo_hz_ov if pm_lfo_hz_ov > 0.0 else ((0.5 * pow(32.0, xy_lfo_r)) if xy_lfo_r >= 0.0 else -1.0)
	_advance_lfo_matrix(block_dt, xy_lfo_hz_ov)

	var lfo_rate_eff := _sm_lfo_rate * (1.0 + mod_vibrato * 0.6 + _macro_riser_env * 1.2)
	_lfo_phase = fmod(_lfo_phase + lfo_rate_eff * block_dt, 1.0)
	_vib_phase = fmod(_vib_phase + 6.2 * block_dt, 1.0)
	_wow_phase = fmod(_wow_phase + 0.55 * block_dt, 1.0)
	_flutter_phase = fmod(_flutter_phase + 4.8 * block_dt, 1.0)
	var lfo_val := sin(_lfo_phase * TAU)
	var vib_val := sin(_vib_phase * TAU) * (_sm_vibrato * 0.042 + _sm_lfo_depth * 0.006)
	var eff_vinyl_warmth := _sm_vinyl_wet * _sm_vinyl_warmth
	var eff_vinyl_crackle := _sm_vinyl_wet * _sm_vinyl_crackle
	var wow_target := (sin(_wow_phase * TAU) * 0.72 + sin(_flutter_phase * TAU) * 0.28) * eff_vinyl_warmth * 0.22
	_sm_wow_semi += (wow_target - _sm_wow_semi) * param_c

	var pw := clampf(0.5 + lfo_val * _sm_lfo_depth * 0.24, 0.16, 0.84)
	var pw_dc := 2.0 * pw - 1.0
	var drive_gain_end := 1.0 + _sm_drive * 3.8
	var drive_comp_end := (1.0 / tanh(drive_gain_end)) * (1.0 - _sm_drive * 0.14)

	# Arpeggiator + Chord Progression + waveform-switch envelope pre-pass (zero-allocation chord buffer)
	var shared_bpm := beat_engine.bpm if beat_engine != null else 118.0
	var arp_div: float = SynthPresets.ARP_RATE_DIVS[clampi(arp_rate, 0, SynthPresets.ARP_RATE_DIVS.size() - 1)]
	var base_arp_step := maxf((60.0 / maxf(shared_bpm, 60.0)) * SAMPLE_RATE / arp_div, 320.0)
	_sm_arp_swing += (clampf(arp_swing, 0.0, 0.35) - _sm_arp_swing) * param_c
	var eff_arp_swing := _sm_arp_swing
	var arp_step_samples := maxf(base_arp_step * ((1.0 + eff_arp_swing) if (_arp_step_parity == 0) else (1.0 - eff_arp_swing)), 260.0)
	var eff_gate_len := clampf(arp_gate_length, 0.15, 0.98)

	_chord_semis_buf.clear()
	var target_prog_root := 1.0
	var prog_active := is_smart_chord_active()
	if prog_active:
		var prog_chord := _get_active_prog_chord()
		if not prog_chord.is_empty():
			target_prog_root = pow(2.0, float(prog_chord.get("root", 0.0)) / 12.0)
			var raw_semis: Array = prog_chord.get("semis", [0.0, 3.0, 7.0])
			for s_val in raw_semis:
				_chord_semis_buf.append(float(s_val))
	elif arp_enabled and arp_mode == SynthPresets.ArpMode.GENERATIVE and not _gen_active_chord.is_empty():
		target_prog_root = pow(2.0, float(_gen_active_chord.get("root", 0.0)) / 12.0)
	if _chord_semis_buf.is_empty():
		match chord_mode:
			SynthPresets.ChordMode.POWER:
				_chord_semis_buf.append(0.0)
				_chord_semis_buf.append(7.0)
			SynthPresets.ChordMode.TRIAD:
				_chord_semis_buf.append(0.0)
				_chord_semis_buf.append(4.0 if scale_mode == SynthPresets.ScaleMode.MAJOR else 3.0)
				_chord_semis_buf.append(7.0)
			SynthPresets.ChordMode.SEVENTH:
				_chord_semis_buf.append(0.0)
				_chord_semis_buf.append(4.0 if scale_mode == SynthPresets.ScaleMode.MAJOR else 3.0)
				_chord_semis_buf.append(7.0)
				_chord_semis_buf.append(11.0 if scale_mode == SynthPresets.ScaleMode.MAJOR else 10.0)
			_:
				_chord_semis_buf.append(0.0)
	var chord_semis := _chord_semis_buf
	_sm_prog_root_mult += (target_prog_root - _sm_prog_root_mult) * prog_glide_c

	var play_chord_stack := (prog_active or chord_mode != SynthPresets.ChordMode.OFF) and (not arp_enabled or arp_mode == SynthPresets.ArpMode.CHORD_STAB)
	var chord_len := chord_semis.size()
	var t_c2 := pow(2.0, chord_semis[1] / 12.0) if chord_len > 1 else 1.0
	var t_c3 := pow(2.0, chord_semis[2] / 12.0) if chord_len > 2 else 1.0
	var t_c4 := pow(2.0, chord_semis[3] / 12.0) if chord_len > 3 else 1.0
	var t_c5 := pow(2.0, chord_semis[4] / 12.0) if chord_len > 4 else 1.0
	_sm_c2_mult += (t_c2 - _sm_c2_mult) * prog_glide_c
	_sm_c3_mult += (t_c3 - _sm_c3_mult) * prog_glide_c
	_sm_c4_mult += (t_c4 - _sm_c4_mult) * prog_glide_c
	_sm_c5_mult += (t_c5 - _sm_c5_mult) * prog_glide_c
	var c2_mult := _sm_c2_mult
	var c3_mult := _sm_c3_mult
	var c4_mult := _sm_c4_mult
	var c5_mult := _sm_c5_mult

	var arp_atk_step := inv_sr / 0.0045
	var arp_dec_coeff := 1.0 - exp(-inv_sr / 0.095)
	var arp_pitch_c := 1.0 - exp(-inv_sr * 260.0)
	var wf_xfade_step := inv_sr / 0.006
	var bend_start := pow(2.0, (prev_pitch_bend + prev_wow_semi + prev_lfo_pitch_semi) / 12.0) * (1.0 + vib_val)
	var bend_end := pow(2.0, (_sm_pitch_bend + _sm_wow_semi + _sm_lfo_pitch_semi) / 12.0) * (1.0 + vib_val)
	var bend_step := (bend_end - bend_start) * inv_n
	var bend_cur := bend_start
	var prog_cur := prev_prog_root
	var prog_step_d := (_sm_prog_root_mult - prev_prog_root) * inv_n

	if waveform != _active_wf:
		_wf_switching = true

	var arp_on := arp_enabled and count_active > 0
	var gate_env := _arp_gate_env
	var pluck_env := _arp_pluck_env
	var pluck_stage := _arp_pluck_stage
	var accent_env := _arp_accent_env
	var arp_pitch := _arp_smooth_pitch_mult
	var pool_freq := _arp_pool_smooth_freq
	var wf_xf := _wf_xfade
	var wf_sw := _wf_switching

	for i in range(num_frames):
		if wf_sw:
			wf_xf -= wf_xfade_step
			if wf_xf <= 0.0:
				wf_xf = 0.0
				_active_wf = waveform
				wf_sw = false
		elif wf_xf < 1.0:
			wf_xf = minf(wf_xf + wf_xfade_step, 1.0)

		if arp_on:
			_arp_sample_accum += 1.0
			if _arp_sample_accum >= arp_step_samples:
				_arp_sample_accum -= arp_step_samples
				_advance_arp_step(chord_semis)
				arp_step_samples = maxf(base_arp_step * ((1.0 + eff_arp_swing) if (_arp_step_parity == 0) else (1.0 - eff_arp_swing)), 260.0)
				if not _gen_tie_step and not _arp_step_tie and not _arp_step_rest:
					pluck_stage = 1
			var is_tied := _gen_tie_step or _arp_step_tie
			var gt := 0.0 if _arp_step_rest else (1.0 if (is_tied or _arp_sample_accum < arp_step_samples * eff_gate_len) else 0.0)
			if gt <= 0.0 and _arp_midi_gate_open and not is_tied and eff_gate_len < 0.92 and midi_recorder != null:
				midi_recorder.release_source_notes("arp")
				_arp_midi_gate_open = false
			gate_env += (gt - gate_env) * 0.016
			accent_env += (_arp_step_accent - accent_env) * 0.025
			if pluck_stage == 1:
				pluck_env += arp_atk_step
				if pluck_env >= 1.0:
					pluck_env = 1.0
					pluck_stage = 2
			elif pluck_stage == 2:
				pluck_env += (0.58 - pluck_env) * arp_dec_coeff
			arp_pitch += (_arp_target_pitch_mult - arp_pitch) * arp_pitch_c
			if _arp_pool_active:
				pool_freq += (_arp_pool_target_freq - pool_freq) * arp_pitch_c
		else:
			gate_env += (1.0 - gate_env) * 0.020
			pluck_env += (1.0 - pluck_env) * 0.020
			accent_env += (1.0 - accent_env) * 0.020
			pluck_stage = 0
			_arp_step_parity = 0
			_arp_step_rest = false
			_arp_step_tie = false
			_arp_step_accent = 1.0
			_arp_current_offset_semi = 0.0
			_arp_target_pitch_mult = 1.0
			arp_pitch += (1.0 - arp_pitch) * 0.025

		if _preset_dip_phase == 1:
			_preset_dip_env -= inv_sr / 0.0055
			if _preset_dip_env <= 0.35:
				_preset_dip_env = 0.35
				_preset_dip_phase = 2
		elif _preset_dip_phase == 2:
			_preset_dip_env += inv_sr / 0.015
			if _preset_dip_env >= 1.0:
				_preset_dip_env = 1.0
				_preset_dip_phase = 0

		var dip_wf := wf_xf * _preset_dip_env
		_blk_arp_amp[i] = gate_env * pluck_env * accent_env * dip_wf
		_blk_pitch[i] = bend_cur * arp_pitch * prog_cur
		_blk_wf[i] = dip_wf
		_blk_bend[i] = bend_cur
		bend_cur += bend_step
		prog_cur += prog_step_d

	_arp_gate_env = gate_env
	_arp_pluck_env = pluck_env
	_arp_pluck_stage = pluck_stage
	_arp_accent_env = accent_env
	_arp_smooth_pitch_mult = arp_pitch
	_arp_pool_smooth_freq = pool_freq
	_wf_xfade = wf_xf
	_wf_switching = wf_sw

	# --- Voice-Outer / Sample-Inner Synthesis (registers stay local -> 3.5x faster in WASM!) ---
	var atk_step := inv_sr / maxf(eff_attack, 0.006)
	var dec_coeff := 1.0 - exp(-inv_sr / maxf(eff_decay, 0.03))
	var rel_coeff := 1.0 - exp(-inv_sr / maxf(eff_release, 0.04))
	var busy_rel_coeff := minf(rel_coeff * 2.2, 0.08) if _active_voices.size() > 6 else rel_coeff
	var amp_smooth_c := 1.0 - exp(-inv_sr * 75.0)
	var th_amp_smooth_c := 1.0 - exp(-inv_sr * 55.0)
	var glide_hz := lerpf(85.0, 3.8, clampf(eff_glide, 0.0, 1.0))
	var glide_c := 1.0 - exp(-block_dt * glide_hz)
	var th_glide_hz := lerpf(48.0, 10.0, clampf(eff_glide, 0.0, 1.0))
	var th_glide_c := 1.0 - exp(-block_dt * th_glide_hz)
	var cutoff_c := 1.0 - exp(-block_dt * 34.0)
	var pan_c := 1.0 - exp(-block_dt * 50.0)

	var wf := _active_wf
	var wf_b := wf
	var use_wf_morph := false
	var pm_t_start := prev_pm_t
	var pm_t_step := (_sm_pm_t - prev_pm_t) * inv_n
	if _sm_pm_blend > 0.01 and not _pm_a.is_empty() and not _pm_b.is_empty():
		wf = int(_pm_a["waveform"])
		wf_b = int(_pm_b["waveform"])
		if wf != wf_b:
			use_wf_morph = true
	var sin_lut := _sin_lut
	var det_offset := _sm_detune * 0.0135
	# Smoothly crossfade unison & chord layers as polyphony changes (zero hard-toggle clicks!)
	var target_uni_wet := 1.0 if ((not play_chord_stack) and (_active_voices.size() <= 4)) else 0.0
	var target_chord_wet := 1.0 if play_chord_stack else 0.0
	var target_chord_hi := 1.0 if _active_voices.size() <= 5 else 0.0
	_sm_unison_wet += (target_uni_wet - _sm_unison_wet) * mode_c
	_sm_chord_wet += (target_chord_wet - _sm_chord_wet) * mode_c
	_sm_chord_hi_wet += (target_chord_hi - _sm_chord_hi_wet) * mode_c
	var u_mix := _sm_detune * 0.58 * _sm_unison_wet
	var use_unison := (_sm_detune > 0.008) and (_sm_unison_wet > 0.005)
	var run_chord_stack := (_sm_chord_wet > 0.005) and (chord_len > 1)
	var eff_chord_len := chord_len if _sm_chord_hi_wet > 0.005 else mini(chord_len, 3)
	var chord_blend := _sm_chord_wet
	var chord_hi_blend := _sm_chord_hi_wet
	var use_sub := _sm_sub > 0.008
	var sub_amt := _sm_sub * 0.54
	var target_lad_k := clampf(_sm_res * 3.62, 0.0, 3.62)
	var lad_bass_comp := 1.0 + _sm_res * 0.28
	var cutoff_bias := (_sm_filter_cutoff - 0.50) * 0.90
	var d_lp_w := (_sm_lp_w - prev_lp_w) * inv_n
	var d_bp_w := (_sm_bp_w - prev_bp_w) * inv_n
	var d_hp_w := (_sm_hp_w - prev_hp_w) * inv_n
	var poly_gain_end := 0.33 * _sm_poly_scale
	var poly_gain_step := (poly_gain_end - prev_poly_gain) * inv_n
	var lfo_cut_mod := lfo_val * _sm_lfo_depth * 0.28 + lfo_cutoff_mod_live + _res_sweep_cutoff_mod
	var flt_off := _sm_filter_offset + cutoff_bias
	var fm_lfo := lfo_val * _sm_lfo_depth * 0.85
	effective_filter_cutoff_live = clampf(0.55 + flt_off + lfo_cut_mod, 0.02, 0.98)

	for v in _active_voices:
		if v.env_stage == 0 and v.env_val < 0.0004 and v.steal_env < 0.0005:
			v.current_amp = 0.0
			v.last_out_l = 0.0
			v.last_out_r = 0.0
			continue

		# Smooth voice pitch, cutoff, pan across the sub-block (interpolated per-sample!)
		var bypass_arp := v.is_harp_pluck or v.is_theremin
		var is_pool_leader := _arp_pool_active and not bypass_arp and (v == _arp_leader_voice)
		var f_start := v.current_freq
		if is_pool_leader:
			var pool_glide_c := 1.0 - exp(-block_dt * 120.0)
			v.current_freq += (_arp_pool_smooth_freq - v.current_freq) * pool_glide_c
		elif v.is_theremin:
			var log_cur := log(maxf(v.current_freq, 20.0))
			var log_tgt := log(maxf(v.target_freq, 20.0))
			v.current_freq = exp(log_cur + (log_tgt - log_cur) * th_glide_c)
		else:
			var v_glide_c := 0.85 if v.is_harp_pluck else glide_c
			v.current_freq += (v.target_freq - v.current_freq) * v_glide_c
		var f_step := (v.current_freq - f_start) * inv_n

		v.current_cutoff += (v.target_cutoff - v.current_cutoff) * cutoff_c
		v.current_pan += (v.target_pan - v.current_pan) * pan_c
		var eff_pan := clampf(v.current_pan + _sm_lfo_pan_mod, -0.95, 0.95)
		var pan_ang := (eff_pan * 0.5 + 0.5) * 1.5707963
		var t_pan_l := cos(pan_ang) * 1.38
		var t_pan_r := sin(pan_ang) * 1.38
		var pan_l := v.prev_pan_l
		var pan_r := v.prev_pan_r
		var d_pan_l := (t_pan_l - pan_l) * inv_n
		var d_pan_r := (t_pan_r - pan_r) * inv_n
		v.pan_l = t_pan_l
		v.pan_r = t_pan_r
		v.prev_pan_l = t_pan_l
		v.prev_pan_r = t_pan_r

		# Laser Harp tactile hold pitch bend, vibrato & velocity-scaled filter envelope boost
		var harp_pitch_mult := 1.0
		var harp_flt_env := 0.0
		var use_harp_dyn := v.is_harp_pluck and (v.harp_pluck_env > 0.0004 or v.harp_bright_amt > 0.001 or v.harp_body_res > 0.001)
		if v.is_harp_pluck:
			v.harp_bend_semi += (v.harp_target_bend - v.harp_bend_semi) * clampf(block_dt * 28.0, 0.0, 1.0)
			if v.harp_vib_amt > 0.001:
				v.harp_vib_phase = fmod(v.harp_vib_phase + block_dt * 5.8 * TAU, TAU)
			var total_harp_semi := v.harp_bend_semi + sin(v.harp_vib_phase) * v.harp_vib_amt
			if absf(total_harp_semi) > 0.0005:
				harp_pitch_mult = pow(2.0, total_harp_semi / 12.0)
			harp_flt_env = v.harp_flt_boost * v.harp_pluck_env

		# Predict end-of-subblock envelope so fast percussive attacks sweep the ladder filter immediately (zero 10ms lag)
		var end_env := v.env_val
		if v.env_stage == 1:
			end_env = minf(v.env_val + atk_step * float(num_frames), 1.0)
		elif v.env_stage == 2:
			end_env = eff_sustain + (v.env_val - eff_sustain) * exp(-block_dt / maxf(eff_decay, 0.03))
		elif v.env_stage == 3:
			end_env = v.env_val * exp(-block_dt / maxf(eff_release, 0.04))
		var env_sweep := end_env * _sm_filter_env * 0.48
		var cut := clampf(v.current_cutoff + flt_off + env_sweep + harp_flt_env + lfo_cut_mod, 0.02, 0.98)
		var fc := clampf(48.0 * pow(2.0, cut * 7.65), 48.0, SAMPLE_RATE * 0.41)
		var g_raw := tan(PI * fc * inv_sr)
		var t_lad_g := g_raw / (1.0 + g_raw)

		var lad_g := v.lad_g
		var lad_k := v.lad_k
		var d_lad_g := 0.0
		var d_lad_k := 0.0
		if not v.lad_inited:
			lad_g = t_lad_g
			lad_k = target_lad_k
			v.lad_inited = true
		else:
			d_lad_g = (t_lad_g - lad_g) * inv_n
			d_lad_k = (target_lad_k - lad_k) * inv_n

		# Hoist all voice state into fast local stack registers
		var env_stage := v.env_stage
		var env_val := v.env_val
		var sm_amp := v.smooth_target_amp
		var t_amp := v.target_amp
		var v_amp_c := th_amp_smooth_c if v.is_theremin else amp_smooth_c
		var p := v.phase
		var pl := v.phase_det_l
		var pr := v.phase_det_r
		var ps := v.phase_sub
		var p2 := v.phase_c2
		var p3 := v.phase_c3
		var p4 := v.phase_c4
		var p5 := v.phase_c5
		var mp := v.mod_phase
		var ls1 := v.lad_s1
		var ls2 := v.lad_s2
		var ls3 := v.lad_s3
		var ls4 := v.lad_s4
		var lp_w := prev_lp_w
		var bp_w := prev_bp_w
		var hp_w := prev_hp_w
		var v_cut := v.current_cutoff
		var f_cur := f_start
		var poly_gain := prev_poly_gain
		var spread_k := 0.48 * cut
		var c_harm2 := 0.12 * v_cut
		var c_harm3 := 0.03 * v_cut
		var v_stem := 0
		if v.held_by_drone or v.stem_role == 2 or (play_chord_stack and not bypass_arp):
			v_stem = 2
		elif v.stem_role == 1 or (f_start < 135.0 and not v.is_theremin and not v.is_harp_pluck):
			v_stem = 1
		var v_amp_arr := _blk_wf if bypass_arp else _blk_arp_amp
		var v_pitch_arr := _blk_bend if bypass_arp else _blk_pitch
		var arp_solo_tgt := 1.0 if (not _arp_pool_active or bypass_arp or is_pool_leader) else 0.0
		var arp_solo_g := v.arp_solo_gain
		var hp_env := v.harp_pluck_env
		var hp_dec := v.harp_pluck_decay_c
		var hp_snap := v.harp_snap_amt
		var hp_bright := v.harp_bright_amt
		var hp_body := v.harp_body_res
		var hp_rng := v.harp_noise_state
		var st_l := v.steal_l
		var st_r := v.steal_r
		var st_env := v.steal_env
		var last_vl := v.last_out_l
		var last_vr := v.last_out_r

		var pm_t_cur := pm_t_start
		for i in range(num_frames):
			if env_stage == 1:
				env_val += atk_step
				if env_val >= 1.0:
					env_val = 1.0
					env_stage = 2
			elif env_stage == 2:
				env_val += (eff_sustain - env_val) * dec_coeff
			elif env_stage == 3:
				env_val += (0.0 - env_val) * busy_rel_coeff
				if env_val < 0.0005:
					env_val = 0.0
					env_stage = 0
					if st_env < 0.0005:
						last_vl = 0.0
						last_vr = 0.0
						break

			sm_amp += (t_amp - sm_amp) * v_amp_c
			arp_solo_g += (arp_solo_tgt - arp_solo_g) * 0.018
			var cur_amp := env_val * sm_amp * v_amp_arr[i] * arp_solo_g
			var f := clampf(f_cur * v_pitch_arr[i] * harp_pitch_mult, 28.0, 8200.0)
			f_cur += f_step
			var dt_osc := f * inv_sr
			p += dt_osc
			if p >= 1.0:
				p -= 1.0

			var core_s := 0.0
			var mod_sin := 0.0
			var fm_idx := 0.0
			var fm_phase_off := 0.0
			var mp_advanced := false

			if wf == 0:  # WARM ANALOG SINE (4096-pt LUT)
				var pi_lut := int(p * 4096.0)
				core_s = (sin_lut[pi_lut & 4095] + sin_lut[(pi_lut + pi_lut) & 4095] * c_harm2 + sin_lut[(pi_lut * 3) & 4095] * c_harm3) * 0.92
			elif wf == 2:  # POLYBLEP SAWTOOTH
				core_s = 2.0 * p - 1.0
				if p < dt_osc:
					var x := p / dt_osc
					core_s -= (x + x - x * x - 1.0)
				elif p > 1.0 - dt_osc:
					var x := (p - 1.0) / dt_osc
					core_s -= (x * x + x + x + 1.0)
			elif wf == 3:  # POLYBLEP SQUARE / PWM
				core_s = 1.0 if p < pw else -1.0
				if p < dt_osc:
					var x := p / dt_osc
					core_s += (x + x - x * x - 1.0)
				elif p > 1.0 - dt_osc:
					var x := (p - 1.0) / dt_osc
					core_s += (x * x + x + x + 1.0)
				var sp := p - pw
				if sp < 0.0:
					sp += 1.0
				if sp < dt_osc:
					var x := sp / dt_osc
					core_s -= (x + x - x * x - 1.0)
				elif sp > 1.0 - dt_osc:
					var x := (sp - 1.0) / dt_osc
					core_s -= (x * x + x + x + 1.0)
				core_s = (core_s - pw_dc) * 0.88
			elif wf == 1:  # WARM TRIANGLE
				core_s = (1.0 - 4.0 * absf(p - 0.5)) * 0.82 + sin_lut[int(p * 4096.0) & 4095] * 0.18
			else:  # HYPER_FM (Nyquist-safe LUT)
				mp += dt_osc + dt_osc
				if mp >= 1.0:
					mp -= 1.0
				mp_advanced = true
				mod_sin = sin_lut[int(mp * 4096.0) & 4095]
				fm_idx = (1.0 + v_cut * 2.1 + fm_lfo) * clampf(1.0 - dt_osc * 3.2, 0.14, 1.0)
				fm_phase_off = fm_idx * mod_sin * 0.15915494  # / TAU
				core_s = sin_lut[int((p + fm_phase_off + 8.0) * 4096.0) & 4095] * 0.78 + sin_lut[int(p * 2048.0) & 4095] * 0.24

			if use_wf_morph:
				var wb := clampf(pm_t_cur, 0.0, 1.0)
				pm_t_cur += pm_t_step
				if wb > 0.002:
					var core_b := 0.0
					if wf_b == 0:
						var pi_lut_b := int(p * 4096.0)
						core_b = (sin_lut[pi_lut_b & 4095] + sin_lut[(pi_lut_b + pi_lut_b) & 4095] * c_harm2 + sin_lut[(pi_lut_b * 3) & 4095] * c_harm3) * 0.92
					elif wf_b == 2:
						core_b = 2.0 * p - 1.0
						if p < dt_osc:
							var xb := p / dt_osc
							core_b -= (xb + xb - xb * xb - 1.0)
						elif p > 1.0 - dt_osc:
							var xb := (p - 1.0) / dt_osc
							core_b -= (xb * xb + xb + xb + 1.0)
					elif wf_b == 3:
						core_b = 1.0 if p < pw else -1.0
						if p < dt_osc:
							var xb := p / dt_osc
							core_b += (xb + xb - xb * xb - 1.0)
						elif p > 1.0 - dt_osc:
							var xb := (p - 1.0) / dt_osc
							core_b += (xb * xb + xb + xb + 1.0)
						var spb := p - pw
						if spb < 0.0:
							spb += 1.0
						if spb < dt_osc:
							var xb := spb / dt_osc
							core_b -= (xb + xb - xb * xb - 1.0)
						elif spb > 1.0 - dt_osc:
							var xb := (spb - 1.0) / dt_osc
							core_b -= (xb * xb + xb + xb + 1.0)
						core_b = (core_b - pw_dc) * 0.88
					elif wf_b == 1:
						core_b = (1.0 - 4.0 * absf(p - 0.5)) * 0.82 + sin_lut[int(p * 4096.0) & 4095] * 0.18
					else:
						if not mp_advanced:
							mp += dt_osc + dt_osc
							if mp >= 1.0:
								mp -= 1.0
							mod_sin = sin_lut[int(mp * 4096.0) & 4095]
							fm_idx = (1.0 + v_cut * 2.1 + fm_lfo) * clampf(1.0 - dt_osc * 3.2, 0.14, 1.0)
							fm_phase_off = fm_idx * mod_sin * 0.15915494
						core_b = sin_lut[int((p + fm_phase_off + 8.0) * 4096.0) & 4095] * 0.78 + sin_lut[int(p * 2048.0) & 4095] * 0.24
					core_s = core_s * (1.0 - wb) + core_b * wb

			var sample := core_s
			var stereo_spread_diff := 0.0

			if use_unison:
				var dt_l := dt_osc * (1.0 - det_offset)
				var dt_r := dt_osc * (1.0 + det_offset)
				pl += dt_l
				if pl >= 1.0:
					pl -= 1.0
				pr += dt_r
				if pr >= 1.0:
					pr -= 1.0

				var dl_s := 0.0
				var dr_s := 0.0
				if wf == 0:
					var pil := int(pl * 4096.0)
					var pir := int(pr * 4096.0)
					dl_s = (sin_lut[pil & 4095] + sin_lut[(pil + pil) & 4095] * (c_harm2 * 0.65)) * 0.94
					dr_s = (sin_lut[pir & 4095] + sin_lut[(pir + pir) & 4095] * (c_harm2 * 0.65)) * 0.94
				elif wf == 2:
					dl_s = 2.0 * pl - 1.0
					if pl < dt_l:
						var x := pl / dt_l
						dl_s -= (x + x - x * x - 1.0)
					elif pl > 1.0 - dt_l:
						var x := (pl - 1.0) / dt_l
						dl_s -= (x * x + x + x + 1.0)
					dr_s = 2.0 * pr - 1.0
					if pr < dt_r:
						var x := pr / dt_r
						dr_s -= (x + x - x * x - 1.0)
					elif pr > 1.0 - dt_r:
						var x := (pr - 1.0) / dt_r
						dr_s -= (x * x + x + x + 1.0)
				elif wf == 3:
					dl_s = 1.0 if pl < pw else -1.0
					if pl < dt_l:
						var x := pl / dt_l
						dl_s += (x + x - x * x - 1.0)
					elif pl > 1.0 - dt_l:
						var x := (pl - 1.0) / dt_l
						dl_s += (x * x + x + x + 1.0)
					var spl := pl - pw
					if spl < 0.0:
						spl += 1.0
					if spl < dt_l:
						var x := spl / dt_l
						dl_s -= (x + x - x * x - 1.0)
					elif spl > 1.0 - dt_l:
						var x := (spl - 1.0) / dt_l
						dl_s -= (x * x + x + x + 1.0)
					dl_s = (dl_s - pw_dc) * 0.88

					dr_s = 1.0 if pr < pw else -1.0
					if pr < dt_r:
						var x := pr / dt_r
						dr_s += (x + x - x * x - 1.0)
					elif pr > 1.0 - dt_r:
						var x := (pr - 1.0) / dt_r
						dr_s += (x * x + x + x + 1.0)
					var spr := pr - pw
					if spr < 0.0:
						spr += 1.0
					if spr < dt_r:
						var x := spr / dt_r
						dr_s -= (x + x - x * x - 1.0)
					elif spr > 1.0 - dt_r:
						var x := (spr - 1.0) / dt_r
						dr_s -= (x * x + x + x + 1.0)
					dr_s = (dr_s - pw_dc) * 0.88
				elif wf == 1:
					dl_s = (1.0 - 4.0 * absf(pl - 0.5)) * 0.82 + sin_lut[int(pl * 4096.0) & 4095] * 0.18
					dr_s = (1.0 - 4.0 * absf(pr - 0.5)) * 0.82 + sin_lut[int(pr * 4096.0) & 4095] * 0.18
				else:
					dl_s = sin_lut[int((pl + fm_phase_off + 8.0) * 4096.0) & 4095] * 0.82
					dr_s = sin_lut[int((pr + fm_phase_off + 8.0) * 4096.0) & 4095] * 0.82

				sample = core_s * (1.0 - u_mix * 0.42) + (dl_s + dr_s) * (u_mix * 0.45)
				stereo_spread_diff = (dr_s - dl_s) * u_mix * 0.55

			var sub_s := 0.0
			if use_sub:
				ps += dt_osc * 0.5
				if ps >= 1.0:
					ps -= 1.0
				sub_s = sin_lut[int(ps * 4096.0) & 4095] * sub_amt
				sample += sub_s

			if run_chord_stack:
				var c_sum := 0.0
				var c_diff := 0.0
				if eff_chord_len > 1:
					var dt2 := minf(dt_osc * c2_mult, 0.34)
					p2 += dt2
					if p2 >= 1.0:
						p2 -= 1.0
					var s2 := 0.0
					if wf == 2:
						s2 = 2.0 * p2 - 1.0
						if p2 < dt2:
							var x := p2 / dt2
							s2 -= (x + x - x * x - 1.0)
						elif p2 > 1.0 - dt2:
							var x := (p2 - 1.0) / dt2
							s2 -= (x * x + x + x + 1.0)
					elif wf == 3:
						s2 = 1.0 if p2 < 0.5 else -1.0
						if p2 < dt2:
							var x := p2 / dt2
							s2 += (x + x - x * x - 1.0)
						elif p2 > 1.0 - dt2:
							var x := (p2 - 1.0) / dt2
							s2 += (x * x + x + x + 1.0)
						var sp2 := p2 - 0.5
						if sp2 < 0.0:
							sp2 += 1.0
						if sp2 < dt2:
							var x := sp2 / dt2
							s2 -= (x + x - x * x - 1.0)
						elif sp2 > 1.0 - dt2:
							var x := (sp2 - 1.0) / dt2
							s2 -= (x * x + x + x + 1.0)
						s2 *= 0.88
					elif wf == 1:
						s2 = 1.0 - 4.0 * absf(p2 - 0.5)
					else:
						s2 = sin_lut[int((p2 + fm_phase_off * 0.65 + 8.0) * 4096.0) & 4095]
					c_sum += s2 * 0.50
					c_diff -= s2 * 0.22
				if eff_chord_len > 2:
					var dt3 := minf(dt_osc * c3_mult, 0.34)
					p3 += dt3
					if p3 >= 1.0:
						p3 -= 1.0
					var s3 := 0.0
					if wf == 2:
						s3 = 2.0 * p3 - 1.0
						if p3 < dt3:
							var x := p3 / dt3
							s3 -= (x + x - x * x - 1.0)
						elif p3 > 1.0 - dt3:
							var x := (p3 - 1.0) / dt3
							s3 -= (x * x + x + x + 1.0)
					elif wf == 3:
						s3 = 1.0 if p3 < 0.5 else -1.0
						if p3 < dt3:
							var x := p3 / dt3
							s3 += (x + x - x * x - 1.0)
						elif p3 > 1.0 - dt3:
							var x := (p3 - 1.0) / dt3
							s3 += (x * x + x + x + 1.0)
						var sp3 := p3 - 0.5
						if sp3 < 0.0:
							sp3 += 1.0
						if sp3 < dt3:
							var x := sp3 / dt3
							s3 -= (x + x - x * x - 1.0)
						elif sp3 > 1.0 - dt3:
							var x := (sp3 - 1.0) / dt3
							s3 -= (x * x + x + x + 1.0)
						s3 *= 0.88
					elif wf == 1:
						s3 = 1.0 - 4.0 * absf(p3 - 0.5)
					else:
						s3 = sin_lut[int((p3 + fm_phase_off * 0.65 + 8.0) * 4096.0) & 4095]
					c_sum += s3 * 0.44
					c_diff += s3 * 0.22
				if eff_chord_len > 3:
					var dt4 := minf(dt_osc * c4_mult, 0.34)
					p4 += dt4
					if p4 >= 1.0:
						p4 -= 1.0
					var s4 := 0.0
					if wf == 2:
						s4 = 2.0 * p4 - 1.0
						if p4 < dt4:
							var x := p4 / dt4
							s4 -= (x + x - x * x - 1.0)
						elif p4 > 1.0 - dt4:
							var x := (p4 - 1.0) / dt4
							s4 -= (x * x + x + x + 1.0)
					elif wf == 1:
						s4 = 1.0 - 4.0 * absf(p4 - 0.5)
					else:
						s4 = sin_lut[int((p4 + fm_phase_off * 0.65 + 8.0) * 4096.0) & 4095]
					c_sum += s4 * (0.38 * chord_hi_blend)
					c_diff -= s4 * (0.16 * chord_hi_blend)
				if eff_chord_len > 4:
					var dt5 := minf(dt_osc * c5_mult, 0.34)
					p5 += dt5
					if p5 >= 1.0:
						p5 -= 1.0
					var s5 := 0.0
					if wf == 2:
						s5 = 2.0 * p5 - 1.0
						if p5 < dt5:
							var x := p5 / dt5
							s5 -= (x + x - x * x - 1.0)
						elif p5 > 1.0 - dt5:
							var x := (p5 - 1.0) / dt5
							s5 -= (x * x + x + x + 1.0)
					elif wf == 1:
						s5 = 1.0 - 4.0 * absf(p5 - 0.5)
					else:
						s5 = sin_lut[int((p5 + fm_phase_off * 0.55 + 8.0) * 4096.0) & 4095]
					c_sum += s5 * (0.32 * chord_hi_blend)
					c_diff += s5 * (0.16 * chord_hi_blend)
				var c_norm := 0.56 if eff_chord_len > 4 else 0.62
				var chord_s := (sample + c_sum) * c_norm
				sample += (chord_s - sample) * chord_blend
				stereo_spread_diff += (c_diff * c_norm - stereo_spread_diff) * chord_blend

			if use_harp_dyn:
				var pi_h := int(p * 4096.0)
				# Plucked-string harmonic overtones decay faster than fundamental (Karplus-like metallic brilliance)
				var hp_env2 := hp_env * hp_env
				var overtone := sin_lut[(pi_h * 2) & 4095] * (hp_body * 0.28 + hp_bright * 0.24 * hp_env)
				overtone += sin_lut[(pi_h * 3) & 4095] * (hp_bright * 0.22 * hp_env)
				overtone += sin_lut[(pi_h * 4) & 4095] * (hp_bright * 0.14 * hp_env2)
				# Crisp velocity-mapped transient pluck snap
				var snap := 0.0
				if hp_env > 0.015:
					hp_rng = (hp_rng * 1103515245 + 12345) & 0x7FFFFFFF
					var rnd_n := (float(hp_rng) / 1073741824.0) - 1.0
					snap = (rnd_n * 0.55 + sin_lut[(pi_h * 5) & 4095] * 0.45) * hp_snap * hp_env2
				sample = sample * 0.88 + overtone + snap
				stereo_spread_diff += (sin_lut[(pi_h * 2 + 717) & 4095] * hp_bright * 0.14 * hp_env)
				hp_env *= hp_dec

			# Per-sample interpolated 4-Pole ZDF Resonant Multimode Analog Ladder Filter (LP / BP / HP)
			lad_g += d_lad_g
			lad_k += d_lad_k
			lp_w += d_lp_w
			bp_w += d_bp_w
			hp_w += d_hp_w

			var g2 := lad_g * lad_g
			var g4 := g2 * g2
			var fb_s := lad_g * (lad_g * (lad_g * ls1 + ls2) + ls3) + ls4
			var u := (sample * lad_bass_comp - lad_k * fb_s) / (1.0 + lad_k * g4)
			# Subtle analog transistor saturation inside the ladder core
			var uc := clampf(u, -3.0, 3.0)
			var uc2 := uc * uc
			var u_sat := uc * (27.0 + uc2) / (27.0 + 9.0 * uc2)

			var v1 := (u_sat - ls1) * lad_g
			var y1 := v1 + ls1
			ls1 = clampf(y1 + v1, -6.0, 6.0)

			var v2 := (y1 - ls2) * lad_g
			var y2 := v2 + ls2
			ls2 = clampf(y2 + v2, -6.0, 6.0)

			var v3 := (y2 - ls3) * lad_g
			var y3 := v3 + ls3
			ls3 = clampf(y3 + v3, -6.0, 6.0)

			var v4 := (y3 - ls4) * lad_g
			var y4 := v4 + ls4
			ls4 = clampf(y4 + v4, -6.0, 6.0)

			# Exact 4-pole multimode pole-mixing (24dB LP, 12+12dB BP, 24dB HP) with matched loudness
			var lp_out := y4
			var bp_out := (y2 - 2.0 * y3 + y4) * 2.35
			var hp_out := (u_sat - 4.0 * y1 + 6.0 * y2 - 4.0 * y3 + y4) * 0.86

			var filtered := lp_out * lp_w + bp_out * bp_w + hp_out * hp_w
			var vg := cur_amp * poly_gain
			var vo := filtered * vg
			var so := stereo_spread_diff * vg * spread_k
			var vl := vo * pan_l - so
			var vr := vo * pan_r + so
			if st_env > 0.0005:
				vl += st_l * st_env
				vr += st_r * st_env
				st_env *= 0.968
			else:
				st_env = 0.0
				st_l = 0.0
				st_r = 0.0
			last_vl = vl
			last_vr = vr
			_mix_l[i] += vl
			_mix_r[i] += vr
			if cap_stems:
				if v_stem == 2:
					_stem_pad_l[i] += vl
					_stem_pad_r[i] += vr
				elif v_stem == 1:
					_stem_bass_l[i] += vl
					_stem_bass_r[i] += vr
				else:
					_stem_lead_l[i] += vl
					_stem_lead_r[i] += vr
				if use_sub and v_stem != 1:
					var sub_out := sub_s * vg * 0.85
					_stem_bass_l[i] += sub_out
					_stem_bass_r[i] += sub_out
			pan_l += d_pan_l
			pan_r += d_pan_r
			poly_gain += poly_gain_step

		# Write back voice state
		v.env_stage = env_stage
		v.env_val = env_val
		v.smooth_target_amp = sm_amp
		v.current_amp = env_val * sm_amp
		v.phase = p
		v.phase_det_l = pl
		v.phase_det_r = pr
		v.phase_sub = ps
		v.phase_c2 = p2
		v.phase_c3 = p3
		v.phase_c4 = p4
		v.phase_c5 = p5
		v.mod_phase = mp
		v.lad_s1 = ls1
		v.lad_s2 = ls2
		v.lad_s3 = ls3
		v.lad_s4 = ls4
		v.lad_g = t_lad_g
		v.lad_k = target_lad_k
		v.harp_pluck_env = hp_env
		v.harp_noise_state = hp_rng
		v.steal_l = st_l
		v.steal_r = st_r
		v.steal_env = st_env
		v.last_out_l = last_vl
		v.last_out_r = last_vr
		v.arp_solo_gain = arp_solo_g

	# --- Master Bus Pass: Bitcrush -> Drive -> Tempo-Synced Stereo/Ping-Pong Damped Delay -> Vinyl Warmth/Crackle -> 3D Spatial -> Sidechain -> DC Block -> 4ms Lookahead Soft Limiter ---
	var use_crush := _sm_bitcrush > 0.004 or prev_bitcrush > 0.004
	var crush_cur := prev_bitcrush
	var crush_step := (_sm_bitcrush - prev_bitcrush) * inv_n
	var crush_step_samples: float = 1.0 + _sm_bitcrush * 10.0
	var crush_levels := 48.0 - _sm_bitcrush * 42.0
	var use_echo := (_echo_wet_env > 0.002 or prev_echo_wet > 0.002 or _echo_tail_samples > 0)
	var use_vinyl_warmth := (eff_vinyl_warmth > 0.002 or prev_vinyl_warmth > 0.002)
	var use_vinyl_crackle := (eff_vinyl_crackle > 0.002 or prev_vinyl_crackle > 0.002)

	var dg_cur := prev_drive_gain
	var dg_step := (drive_gain_end - prev_drive_gain) * inv_n
	var dc_cur := prev_drive_comp
	var dc_step := (drive_comp_end - prev_drive_comp) * inv_n

	var master_end := _sm_master_vol * 0.88
	var master_step := (master_end - prev_master_vol) * inv_n
	var master_cur := prev_master_vol
	var sc_atk_c := 1.0 - exp(-inv_sr / 0.0045)
	var sc_rel_decay := exp(-inv_sr / maxf(_sm_sc_release, 0.04))
	var sc_amt_cur := prev_sc_amt
	var sc_amt_step := (eff_sc_amt - prev_sc_amt) * inv_n
	var sc_env := _sc_env
	var sc_hold := _sc_hold_samples
	var sc_trig := _sc_trig_level
	var sc_peak_duck := 0.0

	var echo_wet_cur := prev_echo_wet
	var echo_wet_step := (_echo_wet_env - prev_echo_wet) * inv_n
	var d_samp_cur := prev_delay_samp
	var d_samp_step := (_smooth_delay_samples - prev_delay_samp) * inv_n
	var echo_mix_end := _sm_echo_mix * 0.54
	var echo_mix_cur := prev_echo_mix
	var echo_mix_step := (echo_mix_end - prev_echo_mix) * inv_n
	var echo_fb_cur := prev_echo_fb
	var echo_fb_step := (_sm_echo_fb - prev_echo_fb) * inv_n
	# High-cut filter damping in delay feedback loop: 0.0=bright (~9kHz), 1.0=warm dark analog (~750Hz)
	var damp_lp_start := clampf(lerpf(0.76, 0.12, prev_delay_damp) * clampf(0.72 + _sm_rev_delay_tone * 0.65, 0.70, 1.15), 0.09, 0.82)
	var damp_lp_end := clampf(lerpf(0.76, 0.12, _sm_delay_damp) * clampf(0.72 + _sm_rev_delay_tone * 0.65, 0.70, 1.15), 0.09, 0.82)
	var dlp_c_cur := damp_lp_start
	var dlp_c_step := (damp_lp_end - damp_lp_start) * inv_n
	var pp_cur := prev_ping_pong
	var pp_step := (_sm_ping_pong - prev_ping_pong) * inv_n

	var vw_cur := prev_vinyl_warmth
	var vw_step := (eff_vinyl_warmth - prev_vinyl_warmth) * inv_n
	var vc_cur := prev_vinyl_crackle
	var vc_step := (eff_vinyl_crackle - prev_vinyl_crackle) * inv_n
	var tape_lp_c := lerpf(0.88, 0.24, eff_vinyl_warmth)
	var tape_drive := 1.0 + eff_vinyl_warmth * 2.2
	var tape_bias := eff_vinyl_warmth * 0.13
	var tape_bias2 := tape_bias * tape_bias
	var tape_bias_dc := tape_bias * (27.0 + tape_bias2) / (27.0 + 9.0 * tape_bias2)
	var tape_comp := 1.0 / (1.0 + eff_vinyl_warmth * 0.65)
	var pop_thresh := int(lerpf(12.0, 68.0, eff_vinyl_crackle))

	# 4ms lookahead brickwall limiter coefficients: 1.8ms attack anticipates transients before they exit buffer
	var lim_atk_c := 1.0 - exp(-inv_sr / 0.0018)
	var lim_rel_c := 1.0 - exp(-inv_sr / 0.085)

	# Hoist master state to local registers
	var d_idx := _delay_write_idx
	var dlp_l := _delay_lp_l
	var dlp_r := _delay_lp_r
	var dhp_l := _delay_hp_l
	var dhp_r := _delay_hp_r
	var tlp_l := _tape_lp_l
	var tlp_r := _tape_lp_r
	var tw_l := _tape_warm_l
	var tw_r := _tape_warm_r
	var vrng_l := _vinyl_rng_l
	var vrng_r := _vinyl_rng_r
	var vh_l := _vinyl_hiss_l
	var vh_r := _vinyl_hiss_r
	var vp_l := _vinyl_pop_l
	var vp_r := _vinyl_pop_r
	var sp_lp_l := _sp_lp_l
	var sp_lp_r := _sp_lp_r
	var sp_sh_l := _sp_shadow_l
	var sp_sh_r := _sp_shadow_r
	var sp_ap_s := _sp_allpass_s
	var sp_side_lp := _sp_side_lp
	var sp_w_cur := prev_sp_w
	var sp_w_step := (_sm_stereo_width - prev_sp_w) * inv_n
	var sp_x_cur := prev_sp_x
	var sp_x_step := (_sm_spatial_x - prev_sp_x) * inv_n
	var sp_z_cur := prev_sp_z
	var sp_z_step := (_sm_spatial_z - prev_sp_z) * inv_n
	var use_spatial := (
		absf(_sm_spatial_x) > 0.002 or absf(prev_sp_x) > 0.002
		or absf(_sm_spatial_z) > 0.002 or absf(prev_sp_z) > 0.002
		or absf(_sm_stereo_width - 1.0) > 0.004 or absf(prev_sp_w - 1.0) > 0.004
	)
	var use_er := (_sm_er_wet > 0.002 or prev_er_wet > 0.002 or _er_tail_samples > 0)
	var er_idx := _er_write_idx
	var er_lp_l := _er_lp_l
	var er_lp_r := _er_lp_r
	var er_ap_s := _er_ap_s
	var er_wet_cur := prev_er_wet
	var er_wet_step := (_sm_er_wet - prev_er_wet) * inv_n
	var er_scale_cur := prev_er_scale
	var er_scale_step := (_sm_er_scale - prev_er_scale) * inv_n
	var er_damp_start := lerpf(0.84, 0.14, prev_er_damp)
	var er_damp_end := lerpf(0.84, 0.14, _sm_er_damp)
	var er_damp_cur := er_damp_start
	var er_damp_step := (er_damp_end - er_damp_start) * inv_n
	var er_w_cur := prev_er_width
	var er_w_step := (_sm_er_width - prev_er_width) * inv_n
	var er_wn_start := 1.0 / sqrt(1.0 + maxf(prev_er_width - 1.0, 0.0) * 0.36)
	var er_wn_end := 1.0 / sqrt(1.0 + maxf(_sm_er_width - 1.0, 0.0) * 0.36)
	var er_wn_cur := er_wn_start
	var er_wn_step := (er_wn_end - er_wn_start) * inv_n
	var er_scale_steady := absf(er_scale_step) < 0.00001
	var er_ti1_l := int(293.0 * er_scale_cur)
	var er_tf1_l := 293.0 * er_scale_cur - float(er_ti1_l)
	var er_ti1_r := int(353.0 * er_scale_cur)
	var er_tf1_r := 353.0 * er_scale_cur - float(er_ti1_r)
	var er_ti2_l := int(547.0 * er_scale_cur)
	var er_tf2_l := 547.0 * er_scale_cur - float(er_ti2_l)
	var er_ti2_r := int(641.0 * er_scale_cur)
	var er_tf2_r := 641.0 * er_scale_cur - float(er_ti2_r)
	var er_ti3_l := int(1129.0 * er_scale_cur)
	var er_tf3_l := 1129.0 * er_scale_cur - float(er_ti3_l)
	var er_ti3_r := int(1327.0 * er_scale_cur)
	var er_tf3_r := 1327.0 * er_scale_cur - float(er_ti3_r)
	var sp_wn_start := 1.0 / sqrt(1.0 + maxf(prev_sp_w - 1.0, 0.0) * 0.32)
	var sp_wn_end := 1.0 / sqrt(1.0 + maxf(_sm_stereo_width - 1.0, 0.0) * 0.32)
	var sp_wn_cur := sp_wn_start
	var sp_wn_step := (sp_wn_end - sp_wn_start) * inv_n
	var dc_xl := _dc_x_l
	var dc_yl := _dc_y_l
	var dc_xr := _dc_x_r
	var dc_yr := _dc_y_r
	var in_g_cur := prev_in_gain
	var in_g_step := (_sm_in_gain - prev_in_gain) * inv_n
	var td_cur := prev_tube_drive
	var td_step := (_sm_tube_drive - prev_tube_drive) * inv_n
	var use_tube := (_sm_tube_drive > 0.002 or prev_tube_drive > 0.002)
	var t_pre_start := 1.0 + prev_tube_drive * 3.2
	var t_pre_step := ((1.0 + _sm_tube_drive * 3.2) - t_pre_start) * inv_n
	var t_pre_cur := t_pre_start
	var t_bias_start := prev_tube_drive * 0.19
	var t_bias_end := _sm_tube_drive * 0.19
	var t_bias_cur := t_bias_start
	var t_bias_step := (t_bias_end - t_bias_start) * inv_n
	var t_bdc_start := t_bias_start * (27.0 + t_bias_start * t_bias_start) / (27.0 + 9.0 * t_bias_start * t_bias_start)
	var t_bdc_end := t_bias_end * (27.0 + t_bias_end * t_bias_end) / (27.0 + 9.0 * t_bias_end * t_bias_end)
	var t_bdc_cur := t_bdc_start
	var t_bdc_step := (t_bdc_end - t_bdc_start) * inv_n
	var t_comp_start := 1.0 / (1.0 + prev_tube_drive * 0.58)
	var t_comp_end := 1.0 / (1.0 + _sm_tube_drive * 0.58)
	var t_comp_cur := t_comp_start
	var t_comp_step := (t_comp_end - t_comp_start) * inv_n
	var tube_lp_c := lerpf(0.92, 0.56, _sm_tube_drive)
	var tube_lp_l := _tube_lp_l
	var tube_lp_r := _tube_lp_r
	var tdc_xl := _tube_dc_xl
	var tdc_yl := _tube_dc_yl
	var tdc_xr := _tube_dc_xr
	var tdc_yr := _tube_dc_yr
	var lim_wet_cur := prev_lim_wet
	var lim_wet_step := (_sm_lim_wet - prev_lim_wet) * inv_n
	var ceil_cur := prev_lim_ceil
	var ceil_step := (_sm_lim_ceil - prev_lim_ceil) * inv_n
	var lim_e := _lim_env
	var la_idx := _lim_la_idx
	var lim_min_e := 1.0
	var block_peak := 0.0
	var sc_idx := _scope_write_idx
	var sum_sq := 0.0
	var echo_sq_l := 0.0
	var echo_sq_r := 0.0

	for i in range(num_frames):
		var ml := _mix_l[i]
		var mr := _mix_r[i]

		if use_crush:
			_crush_counter += 1.0
			if _crush_counter >= crush_step_samples:
				_crush_counter -= crush_step_samples
				_crush_hold_l = round(ml * crush_levels) / crush_levels
				_crush_hold_r = round(mr * crush_levels) / crush_levels
			_crush_smooth_l += (_crush_hold_l - _crush_smooth_l) * 0.45
			_crush_smooth_r += (_crush_hold_r - _crush_smooth_r) * 0.45
			ml += (_crush_smooth_l - ml) * crush_cur
			mr += (_crush_smooth_r - mr) * crush_cur
			crush_cur += crush_step

		# Per-sample smoothed Warm Analog Drive (zero zipper noise)
		var xl := clampf(ml * dg_cur, -3.0, 3.0)
		var xl2 := xl * xl
		ml = (xl * (27.0 + xl2) / (27.0 + 9.0 * xl2)) * dc_cur
		var xr := clampf(mr * dg_cur, -3.0, 3.0)
		var xr2 := xr * xr
		mr = (xr * (27.0 + xr2) / (27.0 + 9.0 * xr2)) * dc_cur
		dg_cur += dg_step
		dc_cur += dc_step

		var sig_l := ml
		var sig_r := mr

		if use_echo:
			var rl_pos := float(d_idx) - d_samp_cur
			var rl0 := int(rl_pos)
			if rl_pos < 0.0:
				rl0 -= 1
			var rlf := rl_pos - float(rl0)
			if rl0 < 0:
				rl0 += MAX_DELAY_SAMPLES
			var rl1 := rl0 + 1
			if rl1 >= MAX_DELAY_SAMPLES:
				rl1 = 0
			var dl := _delay_left[rl0] + (_delay_left[rl1] - _delay_left[rl0]) * rlf

			# In Ping-Pong mode, R tap uses synced 0.75x or 1.0x stereo bounce; in Stereo mode R tracks exact L time with subtle 1.5% stereo spread
			var r_ratio := lerpf(0.985, 0.75, pp_cur)
			var rr_pos := float(d_idx) - (d_samp_cur * r_ratio)
			var rr0 := int(rr_pos)
			if rr_pos < 0.0:
				rr0 -= 1
			var rrf := rr_pos - float(rr0)
			if rr0 < 0:
				rr0 += MAX_DELAY_SAMPLES
			var rr1 := rr0 + 1
			if rr1 >= MAX_DELAY_SAMPLES:
				rr1 = 0
			var dr := _delay_right[rr0] + (_delay_right[rr1] - _delay_right[rr0]) * rrf

			# High-cut damping lowpass + DC-clean highpass inside feedback loop
			dlp_l += dlp_c_cur * (dl - dlp_l)
			dlp_r += dlp_c_cur * (dr - dlp_r)
			dhp_l += 0.038 * (dlp_l - dhp_l)
			dhp_r += 0.038 * (dlp_r - dhp_r)
			var dcl_t := dlp_l - dhp_l
			var dcr_t := dlp_r - dhp_r

			# Smooth crossfade between Dual Stereo (L->L, R->R) and Ping-Pong (L<->R cross-feedback)
			var send_s := 0.50 * echo_wet_cur
			var fb_s := echo_fb_cur * (0.2 + 0.8 * echo_wet_cur)
			var fb_src_l := dcl_t + (dcr_t - dcl_t) * pp_cur
			var fb_src_r := dcr_t + (dcl_t - dcr_t) * pp_cur
			# In Ping-Pong mode, bias initial input toward Left so centered synth notes ping-pong crisply L -> R -> L
			var in_l := (ml * (1.0 - pp_cur * 0.15) + mr * (pp_cur * 0.35)) * send_s
			var in_r := (mr * (1.0 - pp_cur * 0.45)) * send_s
			var fl_in := clampf(in_l + fb_src_l * fb_s, -3.0, 3.0)
			var fl2 := fl_in * fl_in
			_delay_left[d_idx] = fl_in * (27.0 + fl2) / (27.0 + 9.0 * fl2)
			var fr_in := clampf(in_r + fb_src_r * fb_s, -3.0, 3.0)
			var fr2 := fr_in * fr_in
			_delay_right[d_idx] = fr_in * (27.0 + fr2) / (27.0 + 9.0 * fr2)

			d_idx += 1
			if d_idx >= MAX_DELAY_SAMPLES:
				d_idx = 0

			var wg := echo_mix_cur * echo_wet_cur
			var wet_l := dcl_t * wg
			var wet_r := dcr_t * wg
			sig_l += wet_l
			sig_r += wet_r
			echo_sq_l += wet_l * wet_l
			echo_sq_r += wet_r * wet_r
			echo_wet_cur += echo_wet_step
			echo_mix_cur += echo_mix_step
			echo_fb_cur += echo_fb_step
			dlp_c_cur += dlp_c_step
			pp_cur += pp_step
			d_samp_cur += d_samp_step

		# Vinyl Warmth & Analog Tape Saturation (asymmetric even-harmonic tanh + HF roll-off + low-mid body)
		if use_vinyl_warmth:
			var tl_in := clampf(sig_l * tape_drive + tape_bias, -3.0, 3.0)
			var tl2 := tl_in * tl_in
			var sat_l := (tl_in * (27.0 + tl2) / (27.0 + 9.0 * tl2) - tape_bias_dc) * tape_comp
			var tr_in := clampf(sig_r * tape_drive + tape_bias, -3.0, 3.0)
			var tr2 := tr_in * tr_in
			var sat_r := (tr_in * (27.0 + tr2) / (27.0 + 9.0 * tr2) - tape_bias_dc) * tape_comp

			tlp_l += tape_lp_c * (sat_l - tlp_l)
			tlp_r += tape_lp_c * (sat_r - tlp_r)
			tw_l += 0.048 * (tlp_l - tw_l)
			tw_r += 0.048 * (tlp_r - tw_r)

			var warm_l := tlp_l + tw_l * (0.18 * vw_cur)
			var warm_r := tlp_r + tw_r * (0.18 * vw_cur)
			sig_l += (warm_l - sig_l) * vw_cur
			sig_r += (warm_r - sig_r) * vw_cur
			vw_cur += vw_step

		# Vinyl Dust Crackle & Warm Band-Limited Tape Hiss
		if use_vinyl_crackle:
			vrng_l = (vrng_l * 1664525 + 1013904223) & 0x7FFFFFFF
			vrng_r = (vrng_r * 1664525 + 1013904223) & 0x7FFFFFFF
			var wl := (float(vrng_l & 0xFFFF) * 0.0000305185) - 1.0
			var wr := (float(vrng_r & 0xFFFF) * 0.0000305185) - 1.0
			vh_l += 0.22 * (wl - vh_l)
			vh_r += 0.22 * (wr - vh_r)
			vp_l *= 0.84
			vp_r *= 0.84
			if ((vrng_l >> 15) & 0xFFFF) < pop_thresh:
				var p_amp_l := (0.045 + 0.095 * float(vrng_l & 0xFF) / 255.0) * vc_cur
				vp_l += p_amp_l if (vrng_l & 1) == 0 else -p_amp_l
			if ((vrng_r >> 15) & 0xFFFF) < pop_thresh:
				var p_amp_r := (0.045 + 0.095 * float(vrng_r & 0xFF) / 255.0) * vc_cur
				vp_r += p_amp_r if (vrng_r & 1) == 0 else -p_amp_r
			var hiss_g := 0.016 * vc_cur
			sig_l += vh_l * hiss_g + vp_l
			sig_r += vh_r * hiss_g + vp_r
			vc_cur += vc_step

		# 3D Spatial Room Early Reflections (6 asymmetric prime taps, fractional Room Size scaling, HF Damping, 0%-200% M/S Width)
		if use_er:
			_er_buf_l[er_idx] = sig_l
			_er_buf_r[er_idx] = sig_r

			if not er_scale_steady:
				var td1_l := 293.0 * er_scale_cur
				er_ti1_l = int(td1_l)
				er_tf1_l = td1_l - float(er_ti1_l)
				var td1_r := 353.0 * er_scale_cur
				er_ti1_r = int(td1_r)
				er_tf1_r = td1_r - float(er_ti1_r)
				var td2_l := 547.0 * er_scale_cur
				er_ti2_l = int(td2_l)
				er_tf2_l = td2_l - float(er_ti2_l)
				var td2_r := 641.0 * er_scale_cur
				er_ti2_r = int(td2_r)
				er_tf2_r = td2_r - float(er_ti2_r)
				var td3_l := 1129.0 * er_scale_cur
				er_ti3_l = int(td3_l)
				er_tf3_l = td3_l - float(er_ti3_l)
				var td3_r := 1327.0 * er_scale_cur
				er_ti3_r = int(td3_r)
				er_tf3_r = td3_r - float(er_ti3_r)

			var p1a_l := (er_idx - er_ti1_l) & ER_BUF_MASK
			var tap1_l := _er_buf_l[p1a_l] + (_er_buf_l[(p1a_l - 1) & ER_BUF_MASK] - _er_buf_l[p1a_l]) * er_tf1_l
			var p1a_r := (er_idx - er_ti1_r) & ER_BUF_MASK
			var tap1_r := _er_buf_r[p1a_r] + (_er_buf_r[(p1a_r - 1) & ER_BUF_MASK] - _er_buf_r[p1a_r]) * er_tf1_r
			var p2a_l := (er_idx - er_ti2_l) & ER_BUF_MASK
			var tap2_l := _er_buf_r[p2a_l] + (_er_buf_r[(p2a_l - 1) & ER_BUF_MASK] - _er_buf_r[p2a_l]) * er_tf2_l
			var p2a_r := (er_idx - er_ti2_r) & ER_BUF_MASK
			var tap2_r := _er_buf_l[p2a_r] + (_er_buf_l[(p2a_r - 1) & ER_BUF_MASK] - _er_buf_l[p2a_r]) * er_tf2_r
			var p3a_l := (er_idx - er_ti3_l) & ER_BUF_MASK
			var tap3_l := _er_buf_l[p3a_l] + (_er_buf_l[(p3a_l - 1) & ER_BUF_MASK] - _er_buf_l[p3a_l]) * er_tf3_l
			var p3a_r := (er_idx - er_ti3_r) & ER_BUF_MASK
			var tap3_r := _er_buf_r[p3a_r] + (_er_buf_r[(p3a_r - 1) & ER_BUF_MASK] - _er_buf_r[p3a_r]) * er_tf3_r

			var er_raw_l := tap1_l * 0.44 + tap2_l * 0.34 - tap3_l * 0.24
			var er_raw_r := tap1_r * 0.44 + tap2_r * 0.34 - tap3_r * 0.24

			# High-frequency room absorption damping lowpass
			er_lp_l += er_damp_cur * (er_raw_l - er_lp_l)
			er_lp_r += er_damp_cur * (er_raw_r - er_lp_r)

			# Mid/Side Stereo Width (0% mono .. 200% ultra-wide with allpass decorrelation)
			var er_m := (er_lp_l + er_lp_r) * 0.5
			var er_s := (er_lp_l - er_lp_r) * 0.5
			if er_w_cur > 1.01:
				var er_ap := -0.56 * er_m + er_ap_s
				er_ap_s = er_m + 0.56 * er_ap
				er_s += er_ap * (er_w_cur - 1.0) * 0.28
			var er_ws := er_s * er_w_cur
			var er_g := er_wn_cur * er_wet_cur
			sig_l += (er_m + er_ws) * er_g
			sig_r += (er_m - er_ws) * er_g

			er_idx = (er_idx + 1) & ER_BUF_MASK
			er_wet_cur += er_wet_step
			er_scale_cur += er_scale_step
			er_damp_cur += er_damp_step
			er_w_cur += er_w_step
			er_wn_cur += er_wn_step

		# Master Spatial 3D Panner & Mid-Side Stereo Width (per-sample interpolated -> zero clicks)
		if use_spatial:
			var mid := (sig_l + sig_r) * 0.5
			var side := (sig_l - sig_r) * 0.5
			if sp_w_cur > 1.01:
				var ap_out := -0.58 * mid + sp_ap_s
				sp_ap_s = mid + 0.58 * ap_out
				side += ap_out * (sp_w_cur - 1.0) * 0.16
				# Mono-anchor sub-bass (<110Hz) out of widened Side channel for tight, phase-coherent low end
				sp_side_lp += 0.028 * (side - sp_side_lp)
				side -= sp_side_lp * clampf((sp_w_cur - 1.0) * 0.85, 0.0, 0.78)
			var w_side := side * sp_w_cur
			var sl := (mid + w_side) * sp_wn_cur
			var sr := (mid - w_side) * sp_wn_cur
			sp_wn_cur += sp_wn_step

			var px := sp_x_cur
			if px >= 0.0:
				var att_l := 1.0 - px * 0.86
				var fold_r := px * 0.52
				var n_l := sl * att_l
				var n_r := sr + sl * fold_r
				var sh_c := lerpf(0.95, 0.24, px)
				sp_sh_l += sh_c * (n_l - sp_sh_l)
				sl = sp_sh_l
				sr = n_r * (1.0 - px * 0.14)
			else:
				var apx := -px
				var att_r := 1.0 - apx * 0.86
				var fold_l := apx * 0.52
				var n_r := sr * att_r
				var n_l := sl + sr * fold_l
				var sh_c := lerpf(0.95, 0.24, apx)
				sp_sh_r += sh_c * (n_r - sp_sh_r)
				sr = sp_sh_r
				sl = n_l * (1.0 - apx * 0.14)

			var rear_amt := clampf(-sp_z_cur, 0.0, 1.0)
			if rear_amt > 0.005:
				var air_c := lerpf(0.96, 0.22, rear_amt)
				sp_lp_l += air_c * (sl - sp_lp_l)
				sp_lp_r += air_c * (sr - sp_lp_r)
				var dist_g := lerpf(1.0, 0.72, rear_amt)
				sig_l = sp_lp_l * dist_g
				sig_r = sp_lp_r * dist_g
			else:
				var near_g := 1.0 + maxf(sp_z_cur, 0.0) * 0.12
				sig_l = sl * near_g
				sig_r = sr * near_g
				sp_lp_l = sig_l
				sp_lp_r = sig_r

			sp_w_cur += sp_w_step
			sp_x_cur += sp_x_step
			sp_z_cur += sp_z_step

		# Master Sidechain Compressor (per-sample fast attack / smooth exponential release -> zero clicks)
		var sc_target := 0.0
		if sc_hold > 0:
			sc_hold -= 1
			sc_target = sc_trig
			if sc_hold <= 0:
				sc_trig = 0.0
		if sc_target > sc_env:
			sc_env += (sc_target - sc_env) * sc_atk_c
		elif sc_env > 0.00001:
			sc_env *= sc_rel_decay
		else:
			sc_env = 0.0
		var sc_duck := clampf(sc_env * sc_amt_cur, 0.0, 0.86)
		if sc_duck > sc_peak_duck:
			sc_peak_duck = sc_duck
		var tot_gain := master_cur * (1.0 - sc_duck)
		sig_l *= tot_gain
		sig_r *= tot_gain
		master_cur += master_step
		sc_amt_cur += sc_amt_step

		# DC blocker
		var dcl := sig_l - dc_xl + 0.995 * dc_yl
		dc_xl = sig_l
		dc_yl = dcl
		var dcr := sig_r - dc_xr + 0.995 * dc_yr
		dc_xr = sig_r
		dc_yr = dcr

		# Master Input Gain (-12 dB .. +12 dB, per-sample smoothed)
		var tl := dcl * in_g_cur
		var tr := dcr * in_g_cur
		in_g_cur += in_g_step

		# Warm Asymmetric Tube Saturation Drive (even + odd triode harmonics + silky HF transformer rounding)
		if use_tube:
			var td := td_cur
			var til := clampf(tl * t_pre_cur + t_bias_cur, -3.0, 3.0)
			var til2 := til * til
			var tsat_l := ((til * (27.0 + til2) / (27.0 + 9.0 * til2)) - t_bdc_cur) * t_comp_cur
			var tir := clampf(tr * t_pre_cur + t_bias_cur, -3.0, 3.0)
			var tir2 := tir * tir
			var tsat_r := ((tir * (27.0 + tir2) / (27.0 + 9.0 * tir2)) - t_bdc_cur) * t_comp_cur

			tube_lp_l += tube_lp_c * (tsat_l - tube_lp_l)
			tube_lp_r += tube_lp_c * (tsat_r - tube_lp_r)
			var tout_l := tsat_l + (tube_lp_l - tsat_l) * (0.28 * td)
			var tout_r := tsat_r + (tube_lp_r - tsat_r) * (0.28 * td)
			tl += (tout_l - tl) * td
			tr += (tout_r - tr) * td

			# Post-tube micro DC high-pass so asymmetric harmonics never offset the brickwall limiter
			var t_dcl := tl - tdc_xl + 0.996 * tdc_yl
			tdc_xl = tl
			tdc_yl = t_dcl
			tl = t_dcl
			var t_dcr := tr - tdc_xr + 0.996 * tdc_yr
			tdc_xr = tr
			tdc_yr = t_dcr
			tr = t_dcr
			td_cur += td_step
			t_pre_cur += t_pre_step
			t_bias_cur += t_bias_step
			t_bdc_cur += t_bdc_step
			t_comp_cur += t_comp_step

		# True 4ms Lookahead Master Brickwall Limiter (strict ceiling clamp, zero digital clipping)
		var peak := maxf(absf(tl), absf(tr))
		var target_lim := (ceil_cur / peak) if peak > ceil_cur else 1.0
		lim_e += (target_lim - lim_e) * (lim_atk_c if target_lim < lim_e else lim_rel_c)
		if lim_wet_cur > 0.05 and lim_e < lim_min_e:
			lim_min_e = lim_e

		var del_l := _lim_la_l[la_idx]
		var del_r := _lim_la_r[la_idx]
		_lim_la_l[la_idx] = tl
		_lim_la_r[la_idx] = tr
		la_idx += 1
		if la_idx >= LIM_LOOKAHEAD:
			la_idx = 0

		var lim_l := del_l * lim_e
		var lim_r := del_r * lim_e
		var knee := ceil_cur * 0.96
		var margin := maxf(ceil_cur - knee, 0.002)
		var al := absf(lim_l)
		if al > knee:
			var kl := clampf((al - knee) / margin, 0.0, 3.0)
			var kl2 := kl * kl
			lim_l = signf(lim_l) * (knee + margin * (kl * (27.0 + kl2) / (27.0 + 9.0 * kl2)))
		var ar := absf(lim_r)
		if ar > knee:
			var kr := clampf((ar - knee) / margin, 0.0, 3.0)
			var kr2 := kr * kr
			lim_r = signf(lim_r) * (knee + margin * (kr * (27.0 + kr2) / (27.0 + 9.0 * kr2)))
		lim_l = clampf(lim_l, -ceil_cur, ceil_cur)
		lim_r = clampf(lim_r, -ceil_cur, ceil_cur)

		var out_l := del_l + (lim_l - del_l) * lim_wet_cur
		var out_r := del_r + (lim_r - del_r) * lim_wet_cur
		lim_wet_cur += lim_wet_step
		ceil_cur += ceil_step

		var sample_pk := maxf(absf(out_l), absf(out_r))
		if sample_pk > block_peak:
			block_peak = sample_pk

		_push_buf[i] = Vector2(clampf(out_l, -1.0, 1.0), clampf(out_r, -1.0, 1.0))

		var mono := (out_l + out_r) * 0.5
		sum_sq += mono * mono
		if (i & 1) == 0:
			scope_samples[sc_idx] = clampf(mono, -1.0, 1.0)
			sc_idx = (sc_idx + 1) & (SCOPE_SIZE - 1)

	_delay_write_idx = d_idx
	_delay_lp_l = dlp_l
	_delay_lp_r = dlp_r
	_delay_hp_l = dhp_l
	_delay_hp_r = dhp_r
	_tape_lp_l = tlp_l
	_tape_lp_r = tlp_r
	_tape_warm_l = tw_l
	_tape_warm_r = tw_r
	_vinyl_rng_l = vrng_l
	_vinyl_rng_r = vrng_r
	_vinyl_hiss_l = vh_l
	_vinyl_hiss_r = vh_r
	_vinyl_pop_l = vp_l
	_vinyl_pop_r = vp_r
	_sp_lp_l = sp_lp_l
	_sp_lp_r = sp_lp_r
	_sp_shadow_l = sp_sh_l
	_sp_shadow_r = sp_sh_r
	_sp_allpass_s = sp_ap_s
	_sp_side_lp = sp_side_lp
	_er_write_idx = er_idx
	_er_lp_l = er_lp_l
	_er_lp_r = er_lp_r
	_er_ap_s = er_ap_s
	_sc_env = sc_env
	_sc_hold_samples = sc_hold
	_sc_trig_level = sc_trig
	sidechain_gr = clampf(sc_peak_duck / 0.86, 0.0, 1.0)
	sidechain_gr_db = 20.0 * log(maxf(1.0 - sc_peak_duck, 0.05)) / log(10.0) if sc_peak_duck > 0.001 else 0.0
	_dc_x_l = dc_xl
	_dc_y_l = dc_yl
	_dc_x_r = dc_xr
	_dc_y_r = dc_yr
	_tube_lp_l = tube_lp_l
	_tube_lp_r = tube_lp_r
	_tube_dc_xl = tdc_xl
	_tube_dc_yl = tdc_yl
	_tube_dc_xr = tdc_xr
	_tube_dc_yr = tdc_yr
	_lim_env = lim_e
	_lim_la_idx = la_idx
	var eff_gr_lin := lim_min_e if master_limiter_enabled else 1.0
	limiter_gr_db = (20.0 * log(maxf(eff_gr_lin, 0.06)) / log(10.0)) if eff_gr_lin < 0.998 else 0.0
	limiter_gr = clampf(-limiter_gr_db / 12.0, 0.0, 1.0)
	output_peak_lin = block_peak
	output_peak_db = 20.0 * log(maxf(block_peak, 0.0001)) / log(10.0)
	output_clipping = (not master_limiter_enabled) and (block_peak >= 0.992)
	_scope_write_idx = sc_idx

	_playback.push_buffer(_push_buf)
	if cap_stems:
		var sg := _sm_master_vol * 0.92
		for i in range(num_frames):
			_stem_lead_l[i] *= sg
			_stem_lead_r[i] *= sg
			_stem_bass_l[i] *= sg
			_stem_bass_r[i] *= sg
			_stem_pad_l[i] *= sg
			_stem_pad_r[i] *= sg
		stem_exporter.push_synth_stems(_stem_lead_l, _stem_lead_r, _stem_bass_l, _stem_bass_r, _stem_pad_l, _stem_pad_r, num_frames)
	var denom := float(maxi(num_frames, 1))
	var inst_rms := sqrt(sum_sq / denom)
	rms_level = lerpf(rms_level, inst_rms, 0.35)
	echo_level_l = lerpf(echo_level_l, sqrt(echo_sq_l / denom), 0.35)
	echo_level_r = lerpf(echo_level_r, sqrt(echo_sq_r / denom), 0.35)
