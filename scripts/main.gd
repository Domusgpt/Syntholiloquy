extends Control

const STORAGE_KEY := "neon_wave_synth_patch_v1"

enum ActiveTab {
	SYNTH = 0,
	BEAT_PAD = 1,
	SEQ_LOOP = 2,
	LAUNCH_PADS = 3,
}

enum SynthSubTab {
	MAIN = 0,
	OSC = 1,
	LFO = 2,
	ARP = 3,
	FX = 4,
}

@onready var _bg_rect: TextureRect = $BgRect
@onready var _particle_swarm: ParticleSwarmVisualizer = $ParticleSwarm
@onready var _gen_particles: GenerativeParticleVisualizer = $GenerativeParticles
@onready var _spectrum_viz: SpectrumVisualizer = $SpectrumVisualizer
@onready var _playfield: SynthPlayfield = $Playfield
@onready var _beat_playfield: BeatPlayfield = $BeatPlayfield
@onready var _xy_playfield: XyPerformancePad = $XyPlayfield
@onready var _seq_playfield: SeqPlayfield = $SeqPlayfield
@onready var _launch_playfield: LaunchPlayfield = $LaunchPlayfield
@onready var _synth: SynthEngine = $SynthEngine
@onready var _beat: BeatEngine = $BeatEngine
@onready var _looper: LoopRecorder = $LoopRecorder
@onready var _step_seq: StepSequencer = $StepSequencer
@onready var _launch_engine: LaunchPadEngine = $LaunchPadEngine
@onready var _midi_rec: MidiRecorder = $MidiRecorder
@onready var _midi_in: MidiInputManager = $MidiInputManager
@onready var _stem_exporter: StemExporter = $StemExporter
@onready var _gyro: GyroController = $GyroController
@onready var _air_theremin: AirThereminTracker = $AirThereminTracker
@onready var _mic: MicAudioAnalyzer = $MicAudioAnalyzer
@onready var _chord_mem: ChordMemoryEngine = $ChordMemoryEngine
@onready var _llm_bridge: LlmBridge = $LlmBridge
@onready var _click_sfx: AudioStreamPlayer = $UiClickPlayer
@onready var _preset_sfx: AudioStreamPlayer = $UiPresetPlayer

@onready var _hud_root: MarginContainer = $HudLayer/HudRoot
@onready var _hint_label: Label = $HudLayer/HudRoot/MainVBox/PlayfieldSpacer/HintLabel

# Top Bar
@onready var _top_panel: PanelContainer = $HudLayer/HudRoot/MainVBox/TopPanel
@onready var _title_label: Label = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/TitleLabel
@onready var _synth_tab_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/TabBox/SynthTabBtn
@onready var _beat_tab_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/TabBox/BeatTabBtn
@onready var _seq_tab_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/TabBox/SeqTabBtn
@onready var _launch_tab_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/TabBox/LaunchTabBtn
@onready var _tuner: ChromaticTuner = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ChromaticTuner
@onready var _synth_quick_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/SynthQuickBox
@onready var _riser_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/SynthQuickBox/RiserBtn
@onready var _drop_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/SynthQuickBox/DropBtn
@onready var _space_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/SynthQuickBox/SpaceBtn
@onready var _loop_rec_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/SynthQuickBox/LoopRecBtn
@onready var _loop_play_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/SynthQuickBox/LoopPlayBtn
@onready var _loop_len_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/SynthQuickBox/LoopLenBtn
@onready var _loop_clr_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/SynthQuickBox/LoopClrBtn

@onready var _beat_quick_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/BeatQuickBox
@onready var _top_bpm_down_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/BeatQuickBox/TopBpmDownBtn
@onready var _top_bpm_label: Label = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/BeatQuickBox/TopBpmLabel
@onready var _top_bpm_up_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/BeatQuickBox/TopBpmUpBtn
@onready var _top_tap_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/BeatQuickBox/TopTapBtn

@onready var _harp_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/HarpBtn
@onready var _theremin_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/ThereminBtn
@onready var _air_cam_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/AirCamBtn
@onready var _xy_pad_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/XyPadBtn
@onready var _beat_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/BeatBtn
@onready var _arp_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/ArpBtn
@onready var _drone_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/DroneBtn
@onready var _clear_drone_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/ClearDroneBtn
@onready var _gyro_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/GyroBtn
@onready var _zero_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/ZeroBtn
@onready var _mic_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/MicBtn
@onready var _midi_in_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/MidiInBtn
@onready var _ui_size_btn: Button = $HudLayer/HudRoot/MainVBox/TopPanel/TopHBox/ToggleBox/UiSizeBtn

# XY Performance Pad HUD Bar
@onready var _xy_bar_panel: PanelContainer = $HudLayer/HudRoot/MainVBox/XyBarPanel
@onready var _xy_bar_hbox: HBoxContainer = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox
@onready var _xy_bar_row2: HBoxContainer = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarRow2
@onready var _xy_mode_axes_btn: Button = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/XyModeAxesBtn
@onready var _xy_mode_morph_btn: Button = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/XyModeMorphBtn
@onready var _x_axis_lbl: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/XAxisLbl
@onready var _x_axis_option: OptionButton = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/XAxisOption
@onready var _x_val_label: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/XValLabel
@onready var _swap_axes_btn: Button = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/SwapAxesBtn
@onready var _y_axis_lbl: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/YAxisLbl
@onready var _y_axis_option: OptionButton = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/YAxisOption
@onready var _y_val_label: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/YValLabel
@onready var _morph_a_lbl: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphALbl
@onready var _morph_a_option: OptionButton = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphAOption
@onready var _morph_swap_btn: Button = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphSwapBtn
@onready var _morph_b_lbl: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphBLbl
@onready var _morph_b_option: OptionButton = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphBOption
@onready var _morph_pct_label: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphPctLabel
@onready var _morph_y_lbl: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphYLbl
@onready var _morph_y_option: OptionButton = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphYOption
@onready var _morph_audition_btn: Button = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/MorphAuditionBtn
@onready var _puck_count_label: Label = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/PuckCountLabel
@onready var _xy_latch_btn: Button = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/XyLatchBtn
@onready var _xy_clear_btn: Button = $HudLayer/HudRoot/MainVBox/XyBarPanel/XyBarVBox/XyBarHBox/XyClearBtn

# Synth Bottom Rack
@onready var _bottom_panel: PanelContainer = $HudLayer/HudRoot/MainVBox/BottomPanel
@onready var _spectrum_eq_bar: SpectrumEqBar = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SpectrumEqBar
@onready var _synth_rack: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox
@onready var _sub_main_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/SubTabBox/SubMainBtn
@onready var _sub_osc_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/SubTabBox/SubOscBtn
@onready var _sub_lfo_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/SubTabBox/SubLfoBtn
@onready var _sub_arp_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/SubTabBox/SubArpBtn
@onready var _sub_fx_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/SubTabBox/SubFxBtn
@onready var _wave_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/WaveBox
@onready var _scale_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/ScaleBox
@onready var _oct_down_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/OctBox/OctDownBtn
@onready var _oct_val_label: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/OctBox/OctValLabel
@onready var _oct_up_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/OctBox/OctUpBtn
@onready var _midi_rec_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/MidiBox/MidiRecBtn
@onready var _midi_export_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/MidiBox/MidiExportBtn
@onready var _stem_export_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/MidiBox/StemExportBtn
@onready var _rack_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row1/RackToggleBtn

@onready var _row2_stack: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack
@onready var _page_main: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain
@onready var _bank_lbl: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/BankLbl
@onready var _bank_prev_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/BankPrevBtn
@onready var _bank_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/BankPresetOption
@onready var _bank_next_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/BankNextBtn
@onready var _bank_browse_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/BankBrowseBtn
@onready var _ai_bridge_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/AiBridgeBtn
@onready var _bank_desc_label: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/BankDescLabel
@onready var _palette_lbl: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/PaletteLbl
@onready var _palette_prev_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/PalettePrevBtn
@onready var _palette_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/PaletteOption
@onready var _palette_next_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/PaletteNextBtn
@onready var _swarm_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/SwarmBtn
@onready var _gen_particles_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/GenParticlesBtn
@onready var _viz_mode_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/BankThemeRow/VizModeBtn
@onready var _preset_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MainTopRow/PresetBox
@onready var _space_preset_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MainTopRow/SpacePresetBtn
@onready var _hover_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MainTopRow/HoverBtn
@onready var _echo_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MainTopRow/EchoBtn
@onready var _gyro_radar: GyroRadar = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MainTopRow/GyroRadar
@onready var _mood_lbl: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MoodRow/MoodLbl
@onready var _mood_input: LineEdit = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MoodRow/MoodInput
@onready var _mood_apply_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MoodRow/MoodApplyBtn
@onready var _mood_badge_label: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageMain/MoodRow/MoodBadgeLabel

@onready var _page_osc: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageOsc
@onready var _osc_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageOsc/OscPresetOption
@onready var _filter_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageOsc/FilterBox
@onready var _osc_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageOsc/OscSlidersBox

@onready var _page_lfo: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo
@onready var _lfo_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo1Row/LfoPresetOption
@onready var _lfo1_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo1Row/Lfo1ToggleBtn
@onready var _lfo1_monitor: LfoMonitor = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo1Row/Lfo1Monitor
@onready var _lfo1_wave_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo1Row/Lfo1WaveBox
@onready var _lfo1_sync_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo1Row/Lfo1SyncBtn
@onready var _lfo1_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo1Row/Lfo1SlidersBox
@onready var _lfo_off_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo2Row/LfoOffBtn
@onready var _lfo2_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo2Row/Lfo2ToggleBtn
@onready var _lfo2_monitor: LfoMonitor = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo2Row/Lfo2Monitor
@onready var _lfo2_wave_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo2Row/Lfo2WaveBox
@onready var _lfo2_sync_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo2Row/Lfo2SyncBtn
@onready var _lfo2_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageLfo/Lfo2Row/Lfo2SlidersBox

@onready var _page_arp: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp
@onready var _arp_mode_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpTopRow/ArpModeBox
@onready var _arp_oct_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpTopRow/ArpOctBox
@onready var _arp_latch_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpTopRow/ArpLatchBtn
@onready var _arp_rate_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpClockRow/ArpRateBox
@onready var _arp_gate_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpClockRow/ArpGateBox
@onready var _arp_swing_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpClockRow/ArpSwingBox
@onready var _chord_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpClockRow/ChordBox
@onready var _arp_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpRhythmRow/ArpPresetOption
@onready var _arp_len_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpRhythmRow/ArpLenBtn
@onready var _arp_rhythm_preset_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpRhythmRow/ArpRhythmPresetBtn
@onready var _arp_rhythm_grid: ArpRhythmGrid = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ArpRhythmRow/ArpRhythmGrid
@onready var _smart_chord_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ProgRow/SmartChordBtn
@onready var _chord_prog_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ProgRow/ChordProgBox
@onready var _prog_step_mode_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ProgRow/ProgStepModeBtn
@onready var _prog_gen_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ProgRow/ProgGenBtn
@onready var _prog_status_label: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageArp/ProgRow/ProgStatusLabel

@onready var _page_fx: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx
@onready var _fx_top_hbox: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox
@onready var _reverb_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/ReverbSpaceRow/ReverbToggleBtn
@onready var _reverb_preset_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/ReverbSpaceRow/ReverbPresetBox
@onready var _reverb_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/ReverbSpaceRow/ReverbSlidersBox
@onready var _vinyl_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/FxActionRow/VinylBtn
@onready var _vinyl_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/FxActionRow/VinylPresetOption
@onready var _gyro_warp_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/FxActionRow/GyroWarpBtn
@onready var _fx_off_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/FxActionRow/FxOffBtn
@onready var _space_desc_label: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/FxActionRow/SpaceDescLabel
@onready var _delay_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/DelayModuleRow/DelayToggleBtn
@onready var _delay_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/DelayModuleRow/DelayPresetOption
@onready var _delay_sync_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/DelayModuleRow/DelaySyncBox
@onready var _delay_ping_pong_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/DelayModuleRow/DelayPingPongBtn
@onready var _delay_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/DelayModuleRow/DelaySlidersBox
@onready var _fx_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/FxMainVBox/FxSlidersBox
@onready var _sidechain_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SidechainBox
@onready var _sidechain_meter: SidechainMeter = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SidechainBox/SidechainMeter
@onready var _sidechain_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SidechainBox/SidechainCtrlVBox/SidechainBtnRow/SidechainBtn
@onready var _sc_preset_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SidechainBox/SidechainCtrlVBox/SidechainBtnRow/ScPresetBtn
@onready var _sidechain_gr_label: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SidechainBox/SidechainCtrlVBox/SidechainBtnRow/SidechainGrLabel
@onready var _sidechain_sliders_row: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SidechainBox/SidechainCtrlVBox/SidechainSlidersRow
@onready var _spatial_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SpatialBox
@onready var _spatial_pad: SpatialPad = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SpatialBox/SpatialPad
@onready var _spatial_auto_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SpatialBox/SpatialCtrlVBox/SpatialBtnRow/SpatialAutoBtn
@onready var _spatial_preset_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SpatialBox/SpatialCtrlVBox/SpatialBtnRow/SpatialPresetBtn
@onready var _spatial_center_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SpatialBox/SpatialCtrlVBox/SpatialBtnRow/SpatialCenterBtn
@onready var _spatial_width_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/FxTopHBox/SpatialBox/SpatialCtrlVBox/SpatialWidthBox
@onready var _res_sweep_lbl: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/ResSweepRow/ResSweepLbl
@onready var _res_sweep_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/ResSweepRow/ResSweepToggleBtn
@onready var _res_sweep_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/ResSweepRow/ResSweepPresetOption
@onready var _res_sweep_monitor: LfoMonitor = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/ResSweepRow/ResSweepMonitor
@onready var _res_sweep_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/ResSweepRow/ResSweepSlidersBox
@onready var _res_sweep_live_label: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/ResSweepRow/ResSweepLiveLabel
@onready var _bus_comp_row: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/BusCompRow
@onready var _bus_comp_lbl: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/BusCompRow/BusCompLbl
@onready var _bus_comp_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/BusCompRow/BusCompToggleBtn
@onready var _bus_comp_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/BusCompRow/BusCompPresetOption
@onready var _bus_comp_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/BusCompRow/BusCompSlidersBox
@onready var _master_comp_meter: MasterCompMeter = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/BusCompRow/MasterCompMeter
@onready var _master_out_row: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/MasterOutRow
@onready var _master_out_lbl: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/MasterOutRow/MasterOutLbl
@onready var _limiter_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/MasterOutRow/LimiterToggleBtn
@onready var _master_preset_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/MasterOutRow/MasterPresetOption
@onready var _master_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/MasterOutRow/MasterSlidersBox
@onready var _master_limiter_meter: MasterLimiterMeter = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SynthRackVBox/Row2Stack/PageFx/MasterOutRow/MasterLimiterMeter

# Beat Bottom Rack
@onready var _beat_rack: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox
@onready var _beat_pattern_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox/BeatRow1/BeatPatternBox
@onready var _beat_kit_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox/BeatRow1/BeatKitOption
@onready var _beat_fill_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox/BeatRow1/BeatFillBtn
@onready var _beat_play_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox/BeatRow1/BeatPlayBtn
@onready var _beat_rack_toggle_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox/BeatRow1/BeatRackToggleBtn
@onready var _beat_row2: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox/BeatRow2
@onready var _drum_pad_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox/BeatRow2/DrumPadBox
@onready var _beat_sliders_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/BeatRackVBox/BeatRow2/BeatSlidersBox

# Visual Step Sequencer Bottom Rack
@onready var _seq_rack: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox
@onready var _seq_play_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqPlayBtn
@onready var _seq_rec_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqRecBtn
@onready var _seq_len_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqLenBtn
@onready var _seq_synth_mute_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqSynthMuteBtn
@onready var _seq_beat_mute_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqBeatMuteBtn
@onready var _seq_seed_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqSeedBtn
@onready var _seq_export_midi_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqExportMidiBtn
@onready var _seq_export_stems_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqExportStemsBtn
@onready var _seq_undo_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqUndoBtn
@onready var _seq_clr_synth_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqClrSynthBtn
@onready var _seq_clr_beat_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqClrBeatBtn
@onready var _seq_clr_all_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow1/SeqClrAllBtn
@onready var _seq_rate_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow2/SeqRateBox
@onready var _seq_gate_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow2/SeqGateBox
@onready var _seq_swing_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow2/SeqSwingBox
@onready var _seq_midi_mode_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/SeqRackVBox/SeqRow2/SeqMidiModeBtn

# Programmable Launch Pads Bottom Rack
@onready var _launch_rack: VBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox
@onready var _launch_quant_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchRow1/LaunchQuantBox
@onready var _launch_solo_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchRow1/LaunchSoloBtn
@onready var _launch_edit_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchRow1/LaunchEditBtn
@onready var _launch_sync_mem_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchRow1/LaunchSyncMemBtn
@onready var _launch_stop_all_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchRow1/LaunchStopAllBtn
@onready var _launch_reset_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchRow1/LaunchResetBtn

@onready var _launch_edit_row: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow
@onready var _edit_pad_badge: Label = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditPadBadge
@onready var _edit_role_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditRoleBtn
@onready var _edit_chord_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditChordBox
@onready var _edit_chord_mode_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditChordBox/EditChordModeBtn
@onready var _edit_root_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditChordBox/EditRootOption
@onready var _edit_quality_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditChordBox/EditQualityOption
@onready var _edit_prog_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditChordBox/EditProgOption
@onready var _edit_latch_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditChordBox/EditLatchBtn
@onready var _edit_loop_box: HBoxContainer = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditLoopBox
@onready var _edit_loop_option: OptionButton = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditLoopBox/EditLoopOption
@onready var _edit_capture_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditCaptureBtn
@onready var _edit_color_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditColorBtn
@onready var _edit_label_input: LineEdit = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditLabelInput
@onready var _edit_test_btn: Button = $HudLayer/HudRoot/MainVBox/BottomPanel/BottomStack/LaunchRackVBox/LaunchEditRow/EditTestBtn

# Dynamic UI button arrays
var _launch_quant_buttons: Array[Button] = []
var _launch_capture_flash_timer: float = 0.0
var _launch_capture_flash_text: String = ""
var _preset_buttons: Array[Button] = []
var _reverb_preset_buttons: Array[Button] = []
var _delay_sync_buttons: Array[Button] = []
var _wave_buttons: Array[Button] = []
var _scale_buttons: Array[Button] = []
var _filter_buttons: Array[Button] = []
var _lfo1_wave_buttons: Array[Button] = []
var _lfo2_wave_buttons: Array[Button] = []
var _arp_mode_buttons: Array[Button] = []
var _arp_rate_buttons: Array[Button] = []
var _arp_oct_buttons: Array[Button] = []
var _seq_rate_buttons: Array[Button] = []
var _chord_buttons: Array[Button] = []
var _chord_prog_buttons: Array[Button] = []
var _beat_pattern_buttons: Array[Button] = []
var _roll_8_btn: Button
var _roll_16_btn: Button
var _roll_32_btn: Button

# Dynamic slider references
var _sliders: Dictionary = {}  # key -> { "slider": HSlider, "val": Label }

var _active_tab: int = ActiveTab.SYNTH
var _active_sub_tab: int = SynthSubTab.MAIN
var _xy_pad_mode: bool = false
var _morph_a_idx: int = 0
var _morph_b_idx: int = 1
var _last_xy_morph_pct_txt: String = ""
var _active_preset_idx: int = 0
var _active_bank_idx: int = -1
var _all_bank_presets: Array[Dictionary] = []
var _user_presets: Array[Dictionary] = []
var _favorite_ids: Dictionary = {}
var _preset_browser: PresetBrowserModal
var _stem_modal: StemExportModal
var _tuner_panel: ChromaticTunerPanel
var _midi_panel: MidiInputPanel
var _prev_midi_dev_count: int = 0
var _midi_btn_flash_on: bool = false
var _tuner_a4_ref: float = 440.0
var _active_palette_idx: int = 0
var _patch_accent_color: Color = Color(0.10, 0.92, 1.0)
var _accent_color: Color = Color(0.10, 0.92, 1.0)
var _target_bg_tint: Color = Color(1.0, 1.0, 1.0)
var _rack_expanded: bool = true
var _beat_rack_expanded: bool = true
var _hint_alpha: float = 1.0
var _hint_fading: bool = false
var _toast_timer: float = 0.0
var _midi_export_flash_timer: float = 0.0
var _midi_export_flash_text: String = ""
var _seq_export_flash_timer: float = 0.0
var _seq_export_flash_text: String = ""
var _spatial_x: float = 0.0
var _spatial_z: float = 0.0
var _stereo_width: float = 1.0
var _spatial_auto_pan: bool = false
var _spatial_orbit_phase: float = 0.0
var _gyro_fx_warp: bool = true
var _master_input_gain_db: float = 0.0
var _master_tube_drive: float = 0.18
var _master_limiter_enabled: bool = true
var _master_ceiling_db: float = -0.3
var _master_comp_enabled: bool = true
var _master_comp_threshold_db: float = -12.0
var _master_comp_ratio: float = 2.5
var _master_comp_attack_ms: float = 12.0
var _master_comp_release_ms: float = 120.0
var _master_comp_makeup_db: float = 2.0
var _master_bus_comp: AudioEffectCompressor = null
var _master_bus_comp_idx: int = -1
var _master_bus_limiter: AudioEffectLimiter = null
var _master_bus_limiter_idx: int = -1
var _synth_bus_idx: int = -1
var _beat_bus_idx: int = -1
var _comp_env_db: float = -60.0
var _comp_gr_db_live: float = 0.0
var _sc_preset_idx: int = 2
var _spatial_preset_idx: int = 0
var _unsub_auto_save: Callable

# Generative Mood Morph smooth transition state
var _mood_morph_active: bool = false
var _mood_morph_t: float = 0.0
var _mood_morph_dur: float = 1.05
var _mood_morph_start: Dictionary = {}
var _mood_morph_target: Dictionary = {}
var _mood_start_accent: Color = Color(0.10, 0.92, 1.0)
var _mood_target_accent: Color = Color(0.10, 0.92, 1.0)
var _mood_label_text: String = "TONE: READY"
var _mood_badge_color: Color = Color(0.72, 0.86, 0.98, 0.80)

# Per-frame UI dirty caches (prevent redundant theme override invalidations at 60Hz)
var _last_sc_text: String = ""
var _last_sc_mode: int = -1
var _last_prog_text: String = ""
var _last_prog_is_gen: bool = false
var _last_fdbk_warp_txt: String = ""
var _last_crush_warp_txt: String = ""
var _last_xy_puck_txt: String = ""
var _last_xy_x_txt: String = ""
var _last_xy_y_txt: String = ""
var _last_lim_bus_enabled: int = -1
var _last_lim_bus_ceil: float = -999.0
var _last_comp_bus_enabled: int = -1
var _last_comp_thresh: float = -999.0
var _last_comp_ratio: float = -1.0
var _last_comp_attack: float = -1.0
var _last_comp_release: float = -1.0
var _last_comp_makeup: float = -999.0
var _last_res_sweep_txt: String = ""
var _last_res_sweep_active: bool = false

# Live Mic Sync UI & smooth BPM tracking state
var _key_option: OptionButton
var _scale_option: OptionButton
var _arp_key_option: OptionButton
var _arp_scale_option: OptionButton
var _llm_modal: LlmBridgeModal
var _mic_status_pill: PanelContainer
var _mic_status_sb: StyleBoxFlat
var _mic_status_dot: Label
var _mic_status_lbl: Label
var _mic_level_bar: ProgressBar
var _mic_level_fill_sb: StyleBoxFlat
var _mic_track_btn: Button
var _mic_apply_btn: Button
var _mic_recal_btn: Button
var _mic_stop_btn: Button
var _mic_target_bpm: float = 0.0
var _mic_pulse_time: float = 0.0
var _last_mic_badge_txt: String = ""
var _last_mic_btn_txt: String = ""
var _mic_lock_announced: bool = false

# BPM-Locked Chord Memory UI controls (built inside ARP/CHORD rack)
var _cm_enable_btn: Button
var _cm_learn_btn: Button
var _cm_auto_btn: Button
var _cm_quant_btn: Button
var _cm_vl_btn: Button
var _cm_bass_btn: Button
var _cm_inv_btn: Button
var _cm_strum_btn: Button
var _cm_bank_option: OptionButton
var _cm_slot_buttons: Array[Button] = []

# UI Size Scale Tiers (0 = 1x default compact, 1 = 1.25x medium, 2 = 1.5x large)
const UI_SIZE_LABELS := ["UI: 1x", "UI: 1.25x", "UI: 1.5x"]
const UI_SIZE_TOASTS := ["UI SIZE: 1x (COMPACT DEFAULT)", "UI SIZE: 1.25x (MEDIUM)", "UI SIZE: 1.5x (LARGE)"]
const UI_SIZE_SCALES := [1.0, 1.25, 1.50]
var _ui_size_tier: int = 0
var _top_stack: VBoxContainer
var _top_hbox: HBoxContainer
var _top_row2: HBoxContainer
var _toggle_box: HBoxContainer
var _row1_hbox: HBoxContainer
var _row1_wrap: HBoxContainer
var _oct_box: HBoxContainer
var _midi_box: HBoxContainer
var _bank_theme_row: HBoxContainer
var _bank_row2: HBoxContainer
var _fx_aux_row: HBoxContainer
var _bus_comp_wrap_row: HBoxContainer

# Dynamic UI Expansion (floating magnified readout + smooth transform hover/press scaling)
var _focus_layer: CanvasLayer
var _focus_card: PanelContainer
var _focus_card_sb: StyleBoxFlat
var _focus_title_lbl: Label
var _focus_val_lbl: Label
var _focus_bar: ProgressBar
var _focus_bar_fill_sb: StyleBoxFlat
var _focus_active_slider_key: String = ""
var _focus_active_spatial: bool = false
var _focus_tween: Tween
var _expand_tweens: Dictionary = {}  # instance_id -> Tween

var _font_bold: FontVariation
var _font_reg: FontVariation
var _font_mono: FontVariation
var _ui_theme: Theme
var _panel_sb: StyleBoxFlat
var _style_pill_off: StyleBoxFlat
var _style_pill_hover: StyleBoxFlat
var _popup_sb: StyleBoxFlat
var _slider_bg_sb: StyleBoxFlat
var _grab_fill_sb: StyleBoxFlat
var _le_normal_sb: StyleBoxFlat
var _le_focus_sb: StyleBoxFlat
var _top_panel_sb: StyleBoxFlat
var _active_pill_cache: Dictionary = {}  # rgba32 -> StyleBoxFlat


func _ready() -> void:
	if PillowfortGamepad != null:
		PillowfortGamepad.clear_controls()

	_setup_master_audio_bus()
	_setup_fonts_and_theme()
	_setup_responsive_wrap_rows()
	_build_dynamic_controls()
	_apply_smart_form_polish()
	_setup_mic_status_pill()
	_setup_focus_overlay()
	_wire_signals()
	_register_expandable_controls(_hud_root)

	# Wire shared engines & synced clock across all tabs
	_synth.beat_engine = _beat
	_synth.midi_recorder = _midi_rec
	_synth.stem_exporter = _stem_exporter
	_beat.stem_exporter = _stem_exporter
	_looper.synth_engine = _synth
	_looper.beat_engine = _beat
	_step_seq.synth_engine = _synth
	_step_seq.beat_engine = _beat
	_step_seq.midi_recorder = _midi_rec
	_midi_rec.synth_engine = _synth
	_midi_rec.beat_engine = _beat
	_midi_in.synth_engine = _synth
	_midi_in.midi_recorder = _midi_rec
	_midi_in.step_sequencer = _step_seq
	_midi_in.chord_memory = _chord_mem
	_chord_mem.synth_engine = _synth
	_chord_mem.beat_engine = _beat
	_chord_mem.step_sequencer = _step_seq
	_chord_mem.midi_recorder = _midi_rec
	_stem_exporter.synth_engine = _synth
	_stem_exporter.beat_engine = _beat
	_spectrum_viz.synth_engine = _synth
	_spectrum_viz.beat_engine = _beat
	_spectrum_viz.gyro_controller = _gyro
	if _spectrum_eq_bar != null:
		_spectrum_eq_bar.spectrum_viz = _spectrum_viz
		_spectrum_eq_bar.synth_engine = _synth
		_spectrum_eq_bar.beat_engine = _beat
		_spectrum_eq_bar.set_font(_font_mono)
	_particle_swarm.spectrum_viz = _spectrum_viz
	_particle_swarm.synth_engine = _synth
	_particle_swarm.beat_engine = _beat
	_particle_swarm.gyro_controller = _gyro
	_gen_particles.spectrum_viz = _spectrum_viz
	_gen_particles.synth_engine = _synth
	_gen_particles.beat_engine = _beat
	_gen_particles.gyro_controller = _gyro
	_synth.note_triggered.connect(_gen_particles.on_note_attack)
	_beat.drum_triggered.connect(_gen_particles.on_drum_hit)
	_playfield.synth_engine = _synth
	_playfield.gyro_controller = _gyro
	_playfield.air_theremin = _air_theremin
	_playfield.beat_engine = _beat
	_playfield.loop_recorder = _looper
	_playfield.step_sequencer = _step_seq
	_playfield.chord_memory = _chord_mem
	_beat_playfield.beat_engine = _beat
	_beat_playfield.synth_engine = _synth
	_xy_playfield.synth_engine = _synth
	_xy_playfield.beat_engine = _beat
	_xy_playfield.loop_recorder = _looper
	_seq_playfield.step_sequencer = _step_seq
	_seq_playfield.synth_engine = _synth
	_seq_playfield.beat_engine = _beat
	_launch_engine.synth_engine = _synth
	_launch_engine.beat_engine = _beat
	_launch_engine.step_sequencer = _step_seq
	_launch_engine.midi_recorder = _midi_rec
	_launch_playfield.launch_engine = _launch_engine
	_launch_playfield.synth_engine = _synth
	_launch_playfield.beat_engine = _beat

	_llm_bridge.setup(self, _synth, _beat, _step_seq, _launch_engine, _chord_mem, _mic)
	_llm_modal = LlmBridgeModal.new()
	add_child(_llm_modal)
	_llm_modal.setup(_llm_bridge, _font_bold, _font_reg, _font_mono, _accent_color)

	_sync_master_compressor()
	_sync_master_output()
	_apply_sound_bank_by_index(10, false)
	_switch_tab(ActiveTab.SYNTH)
	_switch_synth_sub_tab(SynthSubTab.MAIN)
	_setup_storage()


func _setup_master_audio_bus() -> void:
	# Dedicated Synth bus with native C++ 48kHz stereo Chorus + Studio Hall Reverb
	var synth_bus_idx := AudioServer.get_bus_index(&"Synth")
	if synth_bus_idx == -1:
		AudioServer.add_bus()
		synth_bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(synth_bus_idx, &"Synth")
		AudioServer.set_bus_send(synth_bus_idx, &"Master")
		AudioServer.set_bus_volume_db(synth_bus_idx, -2.5)

		var chorus := AudioEffectChorus.new()
		chorus.voice_count = 2
		chorus.dry = 1.0
		chorus.wet = 0.25
		chorus.set_voice_delay_ms(0, 12.0)
		chorus.set_voice_rate_hz(0, 0.55)
		chorus.set_voice_depth_ms(0, 2.2)
		chorus.set_voice_level_db(0, -1.5)
		chorus.set_voice_cutoff_hz(0, 9500.0)
		chorus.set_voice_pan(0, -0.75)
		chorus.set_voice_delay_ms(1, 17.5)
		chorus.set_voice_rate_hz(1, 0.72)
		chorus.set_voice_depth_ms(1, 2.8)
		chorus.set_voice_level_db(1, -1.5)
		chorus.set_voice_cutoff_hz(1, 9500.0)
		chorus.set_voice_pan(1, 0.75)
		AudioServer.add_bus_effect(synth_bus_idx, chorus)

		var rev := AudioEffectReverb.new()
		rev.predelay_msec = 24.0
		rev.predelay_feedback = 0.15
		rev.room_size = 0.72
		rev.damping = 0.42
		rev.spread = 1.0
		rev.hipass = 0.14
		rev.dry = 1.0
		rev.wet = 0.28
		AudioServer.add_bus_effect(synth_bus_idx, rev)

		var stereo_enh := AudioEffectStereoEnhance.new()
		stereo_enh.pan_pullout = 1.0
		stereo_enh.time_pullout_ms = 0.0
		stereo_enh.surround = 0.0
		AudioServer.add_bus_effect(synth_bus_idx, stereo_enh)
	_synth_bus_idx = synth_bus_idx

	# Dedicated Beat bus with subtle tight studio room ambience
	var beat_bus_idx := AudioServer.get_bus_index(&"Beat")
	if beat_bus_idx == -1:
		AudioServer.add_bus()
		beat_bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(beat_bus_idx, &"Beat")
		AudioServer.set_bus_send(beat_bus_idx, &"Master")
		AudioServer.set_bus_volume_db(beat_bus_idx, -3.0)

		var room := AudioEffectReverb.new()
		room.predelay_msec = 12.0
		room.room_size = 0.26
		room.damping = 0.68
		room.spread = 0.85
		room.hipass = 0.28
		room.dry = 1.0
		room.wet = 0.08
		AudioServer.add_bus_effect(beat_bus_idx, room)
	_beat_bus_idx = beat_bus_idx

	# Master bus punchy studio glue compressor -> brickwall safety limiter -> FFT spectrum analyzer
	var has_comp := false
	var has_limiter := false
	var has_spectrum := false
	for i in range(AudioServer.get_bus_effect_count(0)):
		var fx := AudioServer.get_bus_effect(0, i)
		if fx is AudioEffectCompressor:
			has_comp = true
			_master_bus_comp = fx as AudioEffectCompressor
			_master_bus_comp_idx = i
		elif fx is AudioEffectLimiter:
			has_limiter = true
			_master_bus_limiter = fx as AudioEffectLimiter
			_master_bus_limiter_idx = i
		elif fx is AudioEffectSpectrumAnalyzer:
			has_spectrum = true
	if not has_comp:
		var comp := AudioEffectCompressor.new()
		comp.threshold = _master_comp_threshold_db
		comp.ratio = _master_comp_ratio
		comp.attack_us = clampf(_master_comp_attack_ms * 1000.0, 500.0, 50000.0)
		comp.release_ms = _master_comp_release_ms
		comp.gain = _master_comp_makeup_db
		comp.mix = 1.0
		AudioServer.add_bus_effect(0, comp)
		_master_bus_comp = comp
		_master_bus_comp_idx = AudioServer.get_bus_effect_count(0) - 1
	if not has_limiter:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = _master_ceiling_db
		lim.threshold_db = clampf(_master_ceiling_db - 0.8, -12.0, -0.2)
		lim.soft_clip_db = 1.6
		lim.soft_clip_ratio = 8.0
		AudioServer.add_bus_effect(0, lim)
		_master_bus_limiter = lim
		_master_bus_limiter_idx = AudioServer.get_bus_effect_count(0) - 1
	if not has_spectrum:
		var spec := AudioEffectSpectrumAnalyzer.new()
		spec.buffer_length = 0.08
		spec.tap_back_pos = 0.01
		spec.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_1024
		AudioServer.add_bus_effect(0, spec)


func _exit_tree() -> void:
	if _unsub_auto_save.is_valid():
		_unsub_auto_save.call()


func _make_font(ttf_path: String) -> FontVariation:
	var fv := FontVariation.new()
	if ResourceLoader.exists(ttf_path):
		fv.base_font = load(ttf_path)
	var fallbacks: Array[Font] = []
	if ResourceLoader.exists("res://assets/fonts/NotoSansSymbols2-Regular.ttf"):
		fallbacks.append(load("res://assets/fonts/NotoSansSymbols2-Regular.ttf"))
	if ResourceLoader.exists("res://assets/fonts/NotoEmoji-Regular.ttf"):
		fallbacks.append(load("res://assets/fonts/NotoEmoji-Regular.ttf"))
	fv.fallbacks = fallbacks
	return fv


func _setup_fonts_and_theme() -> void:
	_font_bold = _make_font("res://assets/fonts/ChakraPetch-Bold.ttf")
	_font_reg = _make_font("res://assets/fonts/ChakraPetch-Regular.ttf")
	_font_mono = _make_font("res://assets/fonts/SpaceMono-Bold.ttf")

	_ui_theme = Theme.new()
	_ui_theme.default_font = _font_reg
	_ui_theme.default_font_size = 12

	_panel_sb = StyleBoxFlat.new()
	_panel_sb.bg_color = Color(0.032, 0.042, 0.095, 0.90)
	_panel_sb.border_color = Color(0.16, 0.82, 0.98, 0.34)
	_panel_sb.set_border_width_all(1)
	_panel_sb.set_corner_radius_all(12)
	_panel_sb.content_margin_left = 9.0
	_panel_sb.content_margin_right = 9.0
	_panel_sb.content_margin_top = 5.0
	_panel_sb.content_margin_bottom = 5.0
	_panel_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	_panel_sb.shadow_size = 8
	_panel_sb.shadow_offset = Vector2(0, 2)
	_ui_theme.set_stylebox("panel", "PanelContainer", _panel_sb)
	_top_panel_sb = _panel_sb.duplicate()
	_top_panel.add_theme_stylebox_override("panel", _top_panel_sb)

	_style_pill_off = StyleBoxFlat.new()
	_style_pill_off.bg_color = Color(0.075, 0.098, 0.185, 0.92)
	_style_pill_off.border_color = Color(0.24, 0.34, 0.56, 0.48)
	_style_pill_off.set_border_width_all(1)
	_style_pill_off.set_corner_radius_all(7)
	_style_pill_off.content_margin_left = 6.0
	_style_pill_off.content_margin_right = 6.0
	_style_pill_off.content_margin_top = 4.0
	_style_pill_off.content_margin_bottom = 4.0

	_style_pill_hover = _style_pill_off.duplicate()
	_style_pill_hover.bg_color = Color(0.13, 0.18, 0.32, 0.96)
	_style_pill_hover.border_color = Color(0.32, 0.86, 1.0, 0.80)

	_ui_theme.set_stylebox("normal", "Button", _style_pill_off)
	_ui_theme.set_stylebox("hover", "Button", _style_pill_hover)
	_ui_theme.set_stylebox("pressed", "Button", _style_pill_hover)
	_ui_theme.set_stylebox("disabled", "Button", _style_pill_off)
	_ui_theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	_ui_theme.set_font("font", "Button", _font_bold)
	_ui_theme.set_font_size("font_size", "Button", 12)
	_ui_theme.set_color("font_color", "Button", Color(0.80, 0.88, 0.98))
	_ui_theme.set_color("font_hover_color", "Button", Color(1.0, 1.0, 1.0))
	_ui_theme.set_color("font_pressed_color", "Button", Color(0.04, 0.06, 0.10))
	_ui_theme.set_color("font_disabled_color", "Button", Color(0.42, 0.48, 0.62, 0.58))

	_ui_theme.set_stylebox("normal", "OptionButton", _style_pill_off)
	_ui_theme.set_stylebox("hover", "OptionButton", _style_pill_hover)
	_ui_theme.set_stylebox("pressed", "OptionButton", _style_pill_hover)
	_ui_theme.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	_ui_theme.set_font("font", "OptionButton", _font_bold)
	_ui_theme.set_font_size("font_size", "OptionButton", 11)
	_ui_theme.set_color("font_color", "OptionButton", Color(0.90, 0.96, 1.0))
	_ui_theme.set_color("font_hover_color", "OptionButton", Color(1.0, 1.0, 1.0))
	_ui_theme.set_color("font_pressed_color", "OptionButton", Color(1.0, 1.0, 1.0))

	_popup_sb = StyleBoxFlat.new()
	_popup_sb.bg_color = Color(0.042, 0.055, 0.13, 0.98)
	_popup_sb.border_color = Color(0.18, 0.88, 1.0, 0.65)
	_popup_sb.set_border_width_all(1)
	_popup_sb.set_corner_radius_all(9)
	_popup_sb.content_margin_left = 6.0
	_popup_sb.content_margin_right = 6.0
	_popup_sb.content_margin_top = 6.0
	_popup_sb.content_margin_bottom = 6.0
	_popup_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_popup_sb.shadow_size = 10
	var popup_hover_sb := StyleBoxFlat.new()
	popup_hover_sb.bg_color = Color(0.16, 0.24, 0.44, 0.95)
	popup_hover_sb.set_corner_radius_all(5)
	_ui_theme.set_stylebox("panel", "PopupMenu", _popup_sb)
	_ui_theme.set_stylebox("hover", "PopupMenu", popup_hover_sb)
	_ui_theme.set_font("font", "PopupMenu", _font_bold)
	_ui_theme.set_font_size("font_size", "PopupMenu", 11)
	_ui_theme.set_color("font_color", "PopupMenu", Color(0.84, 0.92, 1.0))
	_ui_theme.set_color("font_hover_color", "PopupMenu", Color(1.0, 1.0, 1.0))

	_slider_bg_sb = StyleBoxFlat.new()
	_slider_bg_sb.bg_color = Color(0.08, 0.11, 0.22, 0.95)
	_slider_bg_sb.border_color = Color(0.22, 0.34, 0.56, 0.42)
	_slider_bg_sb.set_border_width_all(1)
	_slider_bg_sb.set_corner_radius_all(4)
	_slider_bg_sb.content_margin_top = 4.0
	_slider_bg_sb.content_margin_bottom = 4.0
	_ui_theme.set_stylebox("slider", "HSlider", _slider_bg_sb)

	_grab_fill_sb = StyleBoxFlat.new()
	_grab_fill_sb.bg_color = Color(0.10, 0.92, 1.0, 0.90)
	_grab_fill_sb.set_corner_radius_all(4)
	_ui_theme.set_stylebox("grabber_area", "HSlider", _grab_fill_sb)
	_ui_theme.set_stylebox("grabber_area_highlight", "HSlider", _grab_fill_sb)

	_le_normal_sb = StyleBoxFlat.new()
	_le_normal_sb.bg_color = Color(0.03, 0.04, 0.10, 0.94)
	_le_normal_sb.border_color = Color(0.24, 0.54, 0.82, 0.58)
	_le_normal_sb.set_border_width_all(1)
	_le_normal_sb.set_corner_radius_all(7)
	_le_normal_sb.content_margin_left = 10.0
	_le_normal_sb.content_margin_right = 10.0
	_le_normal_sb.content_margin_top = 3.0
	_le_normal_sb.content_margin_bottom = 3.0
	_le_focus_sb = _le_normal_sb.duplicate()
	_le_focus_sb.border_color = Color(0.18, 0.95, 1.0, 0.95)
	_le_focus_sb.bg_color = Color(0.05, 0.07, 0.15, 0.98)
	_ui_theme.set_stylebox("normal", "LineEdit", _le_normal_sb)
	_ui_theme.set_stylebox("focus", "LineEdit", _le_focus_sb)
	_ui_theme.set_font("font", "LineEdit", _font_reg)
	_ui_theme.set_font_size("font_size", "LineEdit", 12)
	_ui_theme.set_color("font_color", "LineEdit", Color(0.92, 0.97, 1.0))
	_ui_theme.set_color("font_placeholder_color", "LineEdit", Color(0.48, 0.58, 0.76, 0.72))
	_ui_theme.set_color("caret_color", "LineEdit", Color(0.18, 0.95, 1.0))

	_hud_root.theme = _ui_theme

	_title_label.add_theme_font_override("font", _font_bold)
	_title_label.add_theme_font_size_override("font_size", 16)
	_title_label.add_theme_color_override("font_color", Color(0.18, 0.95, 1.0))

	_bank_lbl.add_theme_font_override("font", _font_bold)
	_bank_lbl.add_theme_font_size_override("font_size", 11)
	_bank_lbl.add_theme_color_override("font_color", Color(0.18, 0.95, 1.0))
	_bank_desc_label.add_theme_font_override("font", _font_mono)
	_bank_desc_label.add_theme_font_size_override("font_size", 10)
	_bank_desc_label.add_theme_color_override("font_color", Color(0.70, 0.84, 0.96, 0.78))
	_palette_lbl.add_theme_font_override("font", _font_bold)
	_palette_lbl.add_theme_font_size_override("font_size", 11)
	_palette_lbl.add_theme_color_override("font_color", Color(0.98, 0.34, 0.88))

	_mood_lbl.add_theme_font_override("font", _font_bold)
	_mood_lbl.add_theme_font_size_override("font_size", 11)
	_mood_lbl.add_theme_color_override("font_color", Color(0.88, 0.42, 1.0))
	_mood_badge_label.add_theme_font_override("font", _font_mono)
	_mood_badge_label.add_theme_font_size_override("font_size", 11)
	_mood_badge_label.add_theme_color_override("font_color", _mood_badge_color)

	_tuner.set_fonts(_font_bold, _font_mono)

	_x_axis_lbl.add_theme_font_override("font", _font_bold)
	_x_axis_lbl.add_theme_font_size_override("font_size", 11)
	_x_axis_lbl.add_theme_color_override("font_color", Color(0.18, 0.95, 1.0))
	_x_val_label.add_theme_font_override("font", _font_mono)
	_x_val_label.add_theme_font_size_override("font_size", 12)
	_x_val_label.add_theme_color_override("font_color", Color(0.22, 0.96, 1.0))

	_y_axis_lbl.add_theme_font_override("font", _font_bold)
	_y_axis_lbl.add_theme_font_size_override("font_size", 11)
	_y_axis_lbl.add_theme_color_override("font_color", Color(0.98, 0.34, 0.88))
	_y_val_label.add_theme_font_override("font", _font_mono)
	_y_val_label.add_theme_font_size_override("font_size", 12)
	_y_val_label.add_theme_color_override("font_color", Color(0.98, 0.38, 0.90))

	_puck_count_label.add_theme_font_override("font", _font_mono)
	_puck_count_label.add_theme_font_size_override("font_size", 11)
	_puck_count_label.add_theme_color_override("font_color", Color(0.74, 0.86, 0.98, 0.84))

	_morph_a_lbl.add_theme_font_override("font", _font_bold)
	_morph_a_lbl.add_theme_font_size_override("font_size", 12)
	_morph_a_lbl.add_theme_color_override("font_color", Color(0.18, 0.95, 1.0))
	_morph_b_lbl.add_theme_font_override("font", _font_bold)
	_morph_b_lbl.add_theme_font_size_override("font_size", 12)
	_morph_b_lbl.add_theme_color_override("font_color", Color(1.0, 0.28, 0.84))
	_morph_pct_label.add_theme_font_override("font", _font_mono)
	_morph_pct_label.add_theme_font_size_override("font_size", 11)
	_morph_pct_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	_morph_y_lbl.add_theme_font_override("font", _font_bold)
	_morph_y_lbl.add_theme_font_size_override("font_size", 11)
	_morph_y_lbl.add_theme_color_override("font_color", Color(0.68, 0.92, 1.0))

	_prog_status_label.add_theme_font_override("font", _font_mono)
	_prog_status_label.add_theme_font_size_override("font_size", 11)
	_prog_status_label.add_theme_color_override("font_color", Color(0.96, 0.35, 0.88))

	_top_bpm_label.add_theme_font_override("font", _font_mono)
	_top_bpm_label.add_theme_font_size_override("font_size", 13)
	_top_bpm_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.35))

	_oct_val_label.add_theme_font_override("font", _font_mono)
	_oct_val_label.add_theme_font_size_override("font_size", 12)

	_sidechain_gr_label.add_theme_font_override("font", _font_mono)
	_sidechain_gr_label.add_theme_font_size_override("font_size", 10)
	_sidechain_gr_label.add_theme_color_override("font_color", Color(0.72, 0.84, 0.96, 0.78))

	_res_sweep_lbl.add_theme_font_override("font", _font_bold)
	_res_sweep_lbl.add_theme_font_size_override("font_size", 11)
	_res_sweep_lbl.add_theme_color_override("font_color", Color(0.14, 0.96, 0.88))
	_res_sweep_live_label.add_theme_font_override("font", _font_mono)
	_res_sweep_live_label.add_theme_font_size_override("font_size", 11)
	_res_sweep_live_label.add_theme_color_override("font_color", Color(0.72, 0.84, 0.96, 0.78))

	_bus_comp_lbl.add_theme_font_override("font", _font_bold)
	_bus_comp_lbl.add_theme_font_size_override("font_size", 11)
	_bus_comp_lbl.add_theme_color_override("font_color", Color(0.22, 0.94, 1.0))
	_master_comp_meter.set_fonts(_font_bold, _font_mono)

	_master_out_lbl.add_theme_font_override("font", _font_bold)
	_master_out_lbl.add_theme_font_size_override("font_size", 11)
	_master_out_lbl.add_theme_color_override("font_color", Color(1.0, 0.68, 0.22))
	_master_limiter_meter.set_fonts(_font_bold, _font_mono)

	_hint_label.add_theme_font_override("font", _font_bold)
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0, 0.82))
	_hint_label.add_theme_constant_override("outline_size", 3)
	_hint_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))


func _make_active_pill_style(col: Color) -> StyleBoxFlat:
	var key := col.to_rgba32()
	if _active_pill_cache.has(key):
		return _active_pill_cache[key] as StyleBoxFlat
	var pad_h := _style_pill_off.content_margin_left if _style_pill_off != null else 8.0
	var pad_v := _style_pill_off.content_margin_top if _style_pill_off != null else 4.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r, col.g, col.b, 0.92)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.86)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(col.r, col.g, col.b, 0.28)
	sb.shadow_size = 5
	_active_pill_cache[key] = sb
	return sb


func _add_slider_control(parent: HBoxContainer, key: String, title: String, min_v: float, max_v: float, step_v: float, init_v: float, on_change: Callable) -> void:
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 2)

	var hdr := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.76, 0.86, 0.96, 0.88))
	var val := Label.new()
	val.text = ""
	val.add_theme_font_override("font", _font_mono)
	val.add_theme_font_size_override("font_size", 11)
	val.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0, 0.96))
	hdr.add_child(lbl)
	hdr.add_child(val)

	var sl := HSlider.new()
	sl.focus_mode = Control.FOCUS_NONE
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = init_v
	sl.value_changed.connect(func(v: float) -> void:
		on_change.call(v)
		if _focus_active_slider_key == key:
			_update_focus_for_slider(key)
	)
	sl.drag_started.connect(func() -> void:
		_show_focus_for_slider(key)
	)
	sl.drag_ended.connect(func(_changed: bool) -> void:
		if _focus_active_slider_key == key:
			_hide_focus_overlay()
	)
	sl.mouse_entered.connect(func() -> void:
		lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	)
	sl.mouse_exited.connect(func() -> void:
		if _focus_active_slider_key != key:
			lbl.add_theme_color_override("font_color", Color(0.76, 0.86, 0.96, 0.88))
	)

	vbox.add_child(hdr)
	vbox.add_child(sl)
	parent.add_child(vbox)
	_sliders[key] = {"slider": sl, "val": val, "lbl": lbl, "title": title, "vbox": vbox}


func _setup_mic_status_pill() -> void:
	var spacer := _hint_label.get_parent() if _hint_label != null else null
	if spacer == null:
		return

	_mic_status_pill = PanelContainer.new()
	_mic_status_pill.name = "MicStatusPill"
	_mic_status_pill.visible = false
	_mic_status_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_mic_status_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_mic_status_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_mic_status_pill.grow_vertical = Control.GROW_DIRECTION_END
	_mic_status_pill.offset_top = 6.0
	_mic_status_pill.offset_bottom = 38.0

	_mic_status_sb = StyleBoxFlat.new()
	_mic_status_sb.bg_color = Color(0.03, 0.06, 0.11, 0.92)
	_mic_status_sb.border_color = Color(0.16, 1.0, 0.74, 0.82)
	_mic_status_sb.set_border_width_all(1)
	_mic_status_sb.set_corner_radius_all(12)
	_mic_status_sb.content_margin_left = 10.0
	_mic_status_sb.content_margin_right = 8.0
	_mic_status_sb.content_margin_top = 4.0
	_mic_status_sb.content_margin_bottom = 4.0
	_mic_status_pill.add_theme_stylebox_override("panel", _mic_status_sb)

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 6)
	_mic_status_pill.add_child(hb)

	_mic_status_dot = Label.new()
	_mic_status_dot.text = "●"
	_mic_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mic_status_dot.add_theme_font_override("font", _font_bold)
	_mic_status_dot.add_theme_font_size_override("font_size", 13)
	_mic_status_dot.add_theme_color_override("font_color", Color(0.16, 1.0, 0.74))
	hb.add_child(_mic_status_dot)

	_mic_status_lbl = Label.new()
	_mic_status_lbl.text = "MIC LISTENING..."
	_mic_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mic_status_lbl.add_theme_font_override("font", _font_mono)
	_mic_status_lbl.add_theme_font_size_override("font_size", 11)
	_mic_status_lbl.add_theme_color_override("font_color", Color(0.86, 0.98, 1.0, 0.96))
	hb.add_child(_mic_status_lbl)

	_mic_level_bar = ProgressBar.new()
	_mic_level_bar.min_value = 0.0
	_mic_level_bar.max_value = 1.0
	_mic_level_bar.value = 0.0
	_mic_level_bar.show_percentage = false
	_mic_level_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mic_level_bar.custom_minimum_size = Vector2(46.0, 6.0)
	_mic_level_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.12, 0.20, 0.28, 0.72)
	bg_sb.set_corner_radius_all(3)
	_mic_level_fill_sb = StyleBoxFlat.new()
	_mic_level_fill_sb.bg_color = Color(0.16, 1.0, 0.74, 0.95)
	_mic_level_fill_sb.set_corner_radius_all(3)
	_mic_level_bar.add_theme_stylebox_override("background", bg_sb)
	_mic_level_bar.add_theme_stylebox_override("fill", _mic_level_fill_sb)
	hb.add_child(_mic_level_bar)

	_mic_track_btn = Button.new()
	_mic_track_btn.text = "TRACK"
	_mic_track_btn.focus_mode = Control.FOCUS_NONE
	_mic_track_btn.tooltip_text = "Toggle Continuous Auto-Track vs Locked Calibration Snapshot"
	_mic_track_btn.pressed.connect(func() -> void:
		_play_click()
		_mic.set_auto_track(not _mic.auto_track)
		if not _mic.auto_track:
			_mic_target_bpm = 0.0
			_show_status_toast("MIC CALIBRATION LOCKED (MANUAL CONTROL)", 1.8, Color(1.0, 0.78, 0.26))
		else:
			_show_status_toast("MIC CONTINUOUS TRACKING ENABLED", 1.8, Color(0.16, 1.0, 0.78))
		_refresh_ui_state()
	)
	hb.add_child(_mic_track_btn)

	_mic_apply_btn = Button.new()
	_mic_apply_btn.text = "APPLY"
	_mic_apply_btn.focus_mode = Control.FOCUS_NONE
	_mic_apply_btn.tooltip_text = "Immediately Snap Master BPM, Key & Modality to Detected Mic Values"
	_mic_apply_btn.pressed.connect(func() -> void:
		_play_click()
		var applied_parts: Array[String] = []
		if _mic.detected_bpm >= 60.0:
			_beat.bpm = clampf(roundf(_mic.detected_bpm), 60.0, 180.0)
			_mic_target_bpm = _beat.bpm
			applied_parts.append("%d BPM" % int(round(_beat.bpm)))
		if _mic.detected_root >= 0:
			_synth.root_semitone = posmod(_mic.detected_root, 12)
			_synth.scale_mode = clampi(_mic.detected_scale, 0, SynthPresets.SCALE_NAMES.size() - 1)
			_synth.refresh_voice_pitches()
			applied_parts.append(_mic.get_detected_key_short())
		if applied_parts.is_empty():
			_show_status_toast("PLAY AUDIO TO DETECT BPM / KEY FIRST", 2.0, Color(1.0, 0.68, 0.28))
		else:
			_show_status_toast("● APPLIED MIC CALIBRATION: %s" % " · ".join(applied_parts), 2.2, Color(0.18, 1.0, 0.78))
		_refresh_ui_state()
	)
	hb.add_child(_mic_apply_btn)

	_mic_recal_btn = Button.new()
	_mic_recal_btn.text = "RE-CAL"
	_mic_recal_btn.focus_mode = Control.FOCUS_NONE
	_mic_recal_btn.tooltip_text = "Reset Mic Buffers and Recalibrate BPM & Key Fresh"
	_mic_recal_btn.pressed.connect(func() -> void:
		_play_click()
		_mic_target_bpm = 0.0
		_mic_lock_announced = false
		_mic.force_recalibrate()
		_show_status_toast("MIC RECALIBRATING...", 1.6, Color(0.18, 0.90, 1.0))
		_refresh_ui_state()
	)
	hb.add_child(_mic_recal_btn)

	_mic_stop_btn = Button.new()
	_mic_stop_btn.text = "×"
	_mic_stop_btn.focus_mode = Control.FOCUS_NONE
	_mic_stop_btn.tooltip_text = "Stop Microphone Calibration"
	_mic_stop_btn.pressed.connect(func() -> void:
		_play_click()
		_mic_target_bpm = 0.0
		_mic.set_enabled(false)
		_refresh_ui_state()
	)
	hb.add_child(_mic_stop_btn)

	spacer.add_child(_mic_status_pill)


func _setup_focus_overlay() -> void:
	_focus_layer = CanvasLayer.new()
	_focus_layer.name = "FocusReadoutLayer"
	_focus_layer.layer = 16
	add_child(_focus_layer)

	_focus_card = PanelContainer.new()
	_focus_card.visible = false
	_focus_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_card.custom_minimum_size = Vector2(216.0, 62.0)

	_focus_card_sb = StyleBoxFlat.new()
	_focus_card_sb.bg_color = Color(0.04, 0.06, 0.14, 0.96)
	_focus_card_sb.border_color = Color(0.18, 0.95, 1.0, 0.92)
	_focus_card_sb.set_border_width_all(2)
	_focus_card_sb.set_corner_radius_all(10)
	_focus_card_sb.content_margin_left = 14.0
	_focus_card_sb.content_margin_right = 14.0
	_focus_card_sb.content_margin_top = 8.0
	_focus_card_sb.content_margin_bottom = 10.0
	_focus_card_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_focus_card_sb.shadow_size = 12
	_focus_card.add_theme_stylebox_override("panel", _focus_card_sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 5)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 12)

	_focus_title_lbl = Label.new()
	_focus_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_focus_title_lbl.add_theme_font_override("font", _font_bold)
	_focus_title_lbl.add_theme_font_size_override("font_size", 15)
	_focus_title_lbl.add_theme_color_override("font_color", Color(0.76, 0.90, 1.0))

	_focus_val_lbl = Label.new()
	_focus_val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_val_lbl.add_theme_font_override("font", _font_mono)
	_focus_val_lbl.add_theme_font_size_override("font_size", 19)
	_focus_val_lbl.add_theme_color_override("font_color", Color(0.20, 0.98, 1.0))

	top_row.add_child(_focus_title_lbl)
	top_row.add_child(_focus_val_lbl)

	_focus_bar = ProgressBar.new()
	_focus_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_bar.show_percentage = false
	_focus_bar.min_value = 0.0
	_focus_bar.max_value = 1.0
	_focus_bar.custom_minimum_size = Vector2(188.0, 9.0)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.10, 0.14, 0.26, 0.95)
	bar_bg.set_corner_radius_all(4)
	_focus_bar_fill_sb = StyleBoxFlat.new()
	_focus_bar_fill_sb.bg_color = Color(0.14, 0.94, 1.0, 0.96)
	_focus_bar_fill_sb.set_corner_radius_all(4)
	_focus_bar.add_theme_stylebox_override("background", bar_bg)
	_focus_bar.add_theme_stylebox_override("fill", _focus_bar_fill_sb)

	vbox.add_child(top_row)
	vbox.add_child(_focus_bar)
	_focus_card.add_child(vbox)
	_focus_layer.add_child(_focus_card)


func _position_focus_card_above(anchor_ctrl: Control) -> void:
	if _focus_card == null or anchor_ctrl == null:
		return
	var vp := get_viewport_rect().size
	var card_sz := _focus_card.get_combined_minimum_size()
	card_sz.x = maxf(card_sz.x, _focus_card.size.x)
	card_sz.y = maxf(card_sz.y, _focus_card.size.y)
	var g_rect := anchor_ctrl.get_global_rect()
	var cx := g_rect.position.x + g_rect.size.x * 0.5 - card_sz.x * 0.5
	var cy := g_rect.position.y - card_sz.y - 14.0
	if cy < 12.0:
		cy = g_rect.position.y + g_rect.size.y + 12.0
	cx = clampf(cx, 12.0, maxf(vp.x - card_sz.x - 12.0, 12.0))
	cy = clampf(cy, 12.0, maxf(vp.y - card_sz.y - 12.0, 12.0))
	_focus_card.position = Vector2(cx, cy)
	_focus_card.pivot_offset = card_sz * 0.5


func _show_focus_for_slider(key: String) -> void:
	if not _sliders.has(key) or _focus_card == null:
		return
	_focus_active_slider_key = key
	_focus_active_spatial = false
	var entry: Dictionary = _sliders[key]
	var sl: HSlider = entry["slider"] as HSlider
	var lbl: Label = entry["lbl"] as Label
	var vbox: Control = entry["vbox"] as Control
	lbl.add_theme_color_override("font_color", _accent_color)
	_animate_ctrl_scale(vbox, 1.07, 8)
	_focus_bar.visible = true
	_update_focus_for_slider(key)
	_focus_card.visible = true
	_position_focus_card_above(sl)
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_card.modulate.a = 0.0
	_focus_card.scale = Vector2(0.86, 0.86)
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(_focus_card, "scale", Vector2.ONE, 0.13)
	_focus_tween.tween_property(_focus_card, "modulate:a", 1.0, 0.10)


func _update_focus_for_slider(key: String) -> void:
	if not _sliders.has(key) or _focus_card == null:
		return
	var entry: Dictionary = _sliders[key]
	var sl: HSlider = entry["slider"] as HSlider
	var val_lbl: Label = entry["val"] as Label
	var title: String = str(entry["title"])
	var span := maxf(sl.max_value - sl.min_value, 0.0001)
	var norm := clampf((sl.value - sl.min_value) / span, 0.0, 1.0)
	_focus_title_lbl.text = title
	_focus_val_lbl.text = val_lbl.text
	_focus_val_lbl.add_theme_color_override("font_color", _accent_color.lerp(Color.WHITE, 0.25))
	_focus_card_sb.border_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.94)
	_focus_bar_fill_sb.bg_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.96)
	_focus_bar.value = norm
	_position_focus_card_above(sl)


func _show_focus_for_spatial() -> void:
	if _focus_card == null or _spatial_pad == null:
		return
	_focus_active_spatial = true
	_focus_active_slider_key = ""
	_focus_bar.visible = false
	_update_focus_for_spatial()
	_focus_card.visible = true
	_position_focus_card_above(_spatial_pad)
	_spatial_pad.pivot_offset = Vector2(_spatial_pad.size.x * 0.5, _spatial_pad.size.y * 0.85)
	_animate_ctrl_scale(_spatial_pad, 1.22, 10)
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_card.modulate.a = 0.0
	_focus_card.scale = Vector2(0.86, 0.86)
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(_focus_card, "scale", Vector2.ONE, 0.13)
	_focus_tween.tween_property(_focus_card, "modulate:a", 1.0, 0.10)


func _update_focus_for_spatial() -> void:
	if _focus_card == null or _spatial_pad == null:
		return
	var lr_pct := int(round(absf(_spatial_x) * 100.0))
	var lr_str := "C" if lr_pct < 3 else (("R%d%%" % lr_pct) if _spatial_x > 0.0 else ("L%d%%" % lr_pct))
	var fb_pct := int(round(absf(_spatial_z) * 100.0))
	var fb_str := "MID" if fb_pct < 3 else (("NEAR %d%%" % fb_pct) if _spatial_z > 0.0 else ("DEEP %d%%" % fb_pct))
	_focus_title_lbl.text = "3D PAN"
	_focus_val_lbl.text = "%s · %s" % [lr_str, fb_str]
	_focus_val_lbl.add_theme_color_override("font_color", _accent_color.lerp(Color.WHITE, 0.25))
	_focus_card_sb.border_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.94)
	_position_focus_card_above(_spatial_pad)


func _hide_focus_overlay() -> void:
	if not _focus_active_slider_key.is_empty() and _sliders.has(_focus_active_slider_key):
		var entry: Dictionary = _sliders[_focus_active_slider_key]
		(entry["lbl"] as Label).remove_theme_color_override("font_color")
		_animate_ctrl_scale(entry["vbox"] as Control, 1.0, 0)
	if _focus_active_spatial and _spatial_pad != null:
		_animate_ctrl_scale(_spatial_pad, 1.0, 0)
	_focus_active_slider_key = ""
	_focus_active_spatial = false
	if _focus_card == null or not _focus_card.visible:
		return
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_focus_tween.tween_property(_focus_card, "scale", Vector2(0.88, 0.88), 0.12)
	_focus_tween.tween_property(_focus_card, "modulate:a", 0.0, 0.12)
	_focus_tween.chain().tween_callback(func() -> void:
		if _focus_active_slider_key.is_empty() and not _focus_active_spatial:
			_focus_card.visible = false
	)


func _animate_ctrl_scale(ctrl: Control, target_s: float, z_val: int) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	if ctrl != _spatial_pad:
		ctrl.pivot_offset = ctrl.size * 0.5
	ctrl.z_index = z_val
	var cid := ctrl.get_instance_id()
	if _expand_tweens.has(cid):
		var old_tw: Tween = _expand_tweens[cid]
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "scale", Vector2(target_s, target_s), 0.09)
	_expand_tweens[cid] = tw


func _register_expandable_controls(node: Node) -> void:
	if node is BaseButton:
		var btn := node as BaseButton
		if not btn.has_meta("_dyn_expand"):
			btn.set_meta("_dyn_expand", true)
			btn.mouse_entered.connect(func() -> void:
				if not btn.disabled:
					_animate_ctrl_scale(btn, 1.08, 6)
			)
			btn.mouse_exited.connect(func() -> void:
				if not btn.button_pressed:
					_animate_ctrl_scale(btn, 1.0, 0)
			)
			btn.button_down.connect(func() -> void:
				if not btn.disabled:
					_animate_ctrl_scale(btn, 1.13, 8)
			)
			btn.button_up.connect(func() -> void:
				var hovered := btn.get_global_rect().has_point(get_viewport().get_mouse_position())
				_animate_ctrl_scale(btn, 1.08 if hovered else 1.0, 6 if hovered else 0)
			)
	for child in node.get_children():
		_register_expandable_controls(child)


func _setup_responsive_wrap_rows() -> void:
	_tuner.custom_minimum_size = Vector2(128.0, 34.0)
	_top_hbox = _title_label.get_parent() as HBoxContainer
	_toggle_box = _gyro_btn.get_parent() as HBoxContainer
	if _top_panel != null and _top_hbox != null:
		_top_stack = VBoxContainer.new()
		_top_stack.name = "TopStack"
		_top_stack.add_theme_constant_override("separation", 4)
		_top_panel.remove_child(_top_hbox)
		_top_panel.add_child(_top_stack)
		_top_stack.add_child(_top_hbox)
		_top_row2 = HBoxContainer.new()
		_top_row2.name = "TopRow2"
		_top_row2.alignment = BoxContainer.ALIGNMENT_CENTER
		_top_row2.add_theme_constant_override("separation", 6)
		_top_row2.visible = false
		_top_stack.add_child(_top_row2)

	_row1_hbox = _wave_box.get_parent() as HBoxContainer
	_oct_box = _oct_down_btn.get_parent() as HBoxContainer
	_midi_box = _midi_rec_btn.get_parent() as HBoxContainer
	if _synth_rack != null and _row1_hbox != null:
		_row1_wrap = HBoxContainer.new()
		_row1_wrap.name = "Row1Wrap"
		_row1_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
		_row1_wrap.add_theme_constant_override("separation", 8)
		_row1_wrap.visible = false
		_synth_rack.add_child(_row1_wrap)
		_synth_rack.move_child(_row1_wrap, _row1_hbox.get_index() + 1)

	_bank_theme_row = _bank_lbl.get_parent() as HBoxContainer
	if _page_main != null and _bank_theme_row != null:
		_bank_row2 = HBoxContainer.new()
		_bank_row2.name = "BankRow2"
		_bank_row2.alignment = BoxContainer.ALIGNMENT_CENTER
		_bank_row2.add_theme_constant_override("separation", 6)
		_bank_row2.visible = false
		_page_main.add_child(_bank_row2)
		_page_main.move_child(_bank_row2, _bank_theme_row.get_index() + 1)

	if _page_fx != null and _fx_top_hbox != null:
		_fx_aux_row = HBoxContainer.new()
		_fx_aux_row.name = "FxAuxRow"
		_fx_aux_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_fx_aux_row.add_theme_constant_override("separation", 18)
		_fx_aux_row.visible = false
		_page_fx.add_child(_fx_aux_row)
		_page_fx.move_child(_fx_aux_row, _fx_top_hbox.get_index() + 1)

	if _page_fx != null and _bus_comp_row != null:
		_bus_comp_wrap_row = HBoxContainer.new()
		_bus_comp_wrap_row.name = "BusCompWrapRow"
		_bus_comp_wrap_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_bus_comp_wrap_row.add_theme_constant_override("separation", 8)
		_bus_comp_wrap_row.visible = false
		_page_fx.add_child(_bus_comp_wrap_row)
		_page_fx.move_child(_bus_comp_wrap_row, _bus_comp_row.get_index() + 1)


func _make_smart_divider(height_px: float = 20.0) -> ColorRect:
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(1.0, height_px)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	div.color = Color(0.32, 0.50, 0.78, 0.28)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return div


func _wrap_in_smart_card(ctrl: Control, accent: Color) -> PanelContainer:
	if ctrl == null:
		return null
	var p := ctrl.get_parent()
	if p == null:
		return null
	var idx := ctrl.get_index()
	var card := PanelContainer.new()
	card.name = ctrl.name + "Card"
	card.size_flags_horizontal = ctrl.size_flags_horizontal
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.048, 0.064, 0.135, 0.78)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.30)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	card.add_theme_stylebox_override("panel", sb)
	p.remove_child(ctrl)
	card.add_child(ctrl)
	p.add_child(card)
	p.move_child(card, idx)
	return card


func _apply_smart_form_polish() -> void:
	# Subtle vertical hairline dividers between logical functional groups in Top Bar & Bottom Rack
	if _top_hbox != null and _tuner != null and _tuner.get_parent() == _top_hbox:
		var d1 := _make_smart_divider(22.0)
		_top_hbox.add_child(d1)
		_top_hbox.move_child(d1, _tuner.get_index())
	if _row1_hbox != null and _wave_box != null and _wave_box.get_parent() == _row1_hbox:
		var d2 := _make_smart_divider(20.0)
		_row1_hbox.add_child(d2)
		_row1_hbox.move_child(d2, _wave_box.get_index())

	# Frame the Master Dynamics & Bus Compressor rows in sleek recessed smart-form module cards
	_wrap_in_smart_card(_bus_comp_row, Color(0.18, 0.92, 1.0))
	_wrap_in_smart_card(_master_out_row, Color(1.0, 0.64, 0.20))

	# Keep _bus_comp_wrap_row positioned right after BusCompRow's card
	if _page_fx != null and _bus_comp_wrap_row != null and _bus_comp_row != null:
		var bc_holder := _bus_comp_row.get_parent()
		if bc_holder != null and bc_holder.get_parent() == _page_fx:
			_page_fx.move_child(_bus_comp_wrap_row, bc_holder.get_index() + 1)


func _reparent_keep(ctrl: Control, new_parent: Node) -> void:
	if ctrl == null or new_parent == null or ctrl.get_parent() == new_parent:
		return
	var old_p := ctrl.get_parent()
	if old_p != null:
		old_p.remove_child(ctrl)
	new_parent.add_child(ctrl)


func _apply_ui_size_tier(tier: int, show_toast: bool = false) -> void:
	_ui_size_tier = clampi(tier, 0, UI_SIZE_SCALES.size() - 1)
	var s: float = UI_SIZE_SCALES[_ui_size_tier]
	var wrap_rows := (_ui_size_tier > 0)
	var font_scale := 1.0 if _ui_size_tier == 0 else (1.18 if _ui_size_tier == 1 else 1.32)
	var pad_h := 6.0 if _ui_size_tier == 0 else (7.5 if _ui_size_tier == 1 else 8.5)
	var pad_v := 4.0 if _ui_size_tier == 0 else (4.8 if _ui_size_tier == 1 else 5.5)

	# Reflow wide horizontal bars into 2 clean centered rows when enlarged (zero off-screen clipping!)
	if _top_row2 != null and _top_hbox != null and _toggle_box != null:
		_reparent_keep(_toggle_box, _top_row2 if wrap_rows else _top_hbox)
		_top_row2.visible = wrap_rows
	if _row1_wrap != null and _row1_hbox != null:
		var r1_target: Node = _row1_wrap if wrap_rows else _row1_hbox
		_reparent_keep(_scale_box, r1_target)
		_reparent_keep(_oct_box, r1_target)
		_reparent_keep(_midi_box, r1_target)
		_reparent_keep(_rack_toggle_btn, r1_target)
		_row1_wrap.visible = wrap_rows
	if _bank_row2 != null and _bank_theme_row != null:
		var b_target: Node = _bank_row2 if wrap_rows else _bank_theme_row
		_reparent_keep(_palette_lbl, b_target)
		_reparent_keep(_palette_prev_btn, b_target)
		_reparent_keep(_palette_option, b_target)
		_reparent_keep(_palette_next_btn, b_target)
		_reparent_keep(_swarm_btn, b_target)
		_reparent_keep(_gen_particles_btn, b_target)
		_reparent_keep(_viz_mode_btn, b_target)
		_bank_row2.visible = wrap_rows
	if _fx_aux_row != null and _fx_top_hbox != null:
		var fx_aux_target: Node = _fx_aux_row if wrap_rows else _fx_top_hbox
		_reparent_keep(_sidechain_box, fx_aux_target)
		_reparent_keep(_spatial_box, fx_aux_target)
		_fx_aux_row.visible = wrap_rows
	if _bus_comp_wrap_row != null:
		_bus_comp_wrap_row.visible = false
	if _xy_bar_row2 != null and _xy_bar_hbox != null:
		var xy_aux_target: Node = _xy_bar_row2 if wrap_rows else _xy_bar_hbox
		_reparent_keep(_morph_pct_label, xy_aux_target)
		_reparent_keep(_morph_y_lbl, xy_aux_target)
		_reparent_keep(_morph_y_option, xy_aux_target)
		_reparent_keep(_morph_audition_btn, xy_aux_target)
		_reparent_keep(_puck_count_label, xy_aux_target)
		_reparent_keep(_xy_latch_btn, xy_aux_target)
		_reparent_keep(_xy_clear_btn, xy_aux_target)
		_xy_bar_row2.visible = wrap_rows

	if _ui_theme != null:
		_ui_theme.default_font_size = int(round(12.0 * font_scale))
		_ui_theme.set_font_size("font_size", "Button", int(round(12.0 * font_scale)))
		_ui_theme.set_font_size("font_size", "OptionButton", int(round(11.0 * font_scale)))
		_ui_theme.set_font_size("font_size", "PopupMenu", int(round(11.0 * font_scale)))
		_ui_theme.set_font_size("font_size", "LineEdit", int(round(12.0 * font_scale)))

	for sb in [_style_pill_off, _style_pill_hover]:
		if sb != null:
			sb.content_margin_left = pad_h
			sb.content_margin_right = pad_h
			sb.content_margin_top = pad_v
			sb.content_margin_bottom = pad_v
	if _slider_bg_sb != null:
		var sl_pad := 4.0 if _ui_size_tier == 0 else (5.0 if _ui_size_tier == 1 else 6.0)
		_slider_bg_sb.content_margin_top = sl_pad
		_slider_bg_sb.content_margin_bottom = sl_pad

	_active_pill_cache.clear()

	# Scale key label font sizes cleanly
	_title_label.add_theme_font_size_override("font_size", int(round(16.0 * font_scale)))
	_bank_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_bank_desc_label.add_theme_font_size_override("font_size", int(round(10.0 * font_scale)))
	_palette_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_mood_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_mood_badge_label.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_x_axis_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_x_val_label.add_theme_font_size_override("font_size", int(round(12.0 * font_scale)))
	_y_axis_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_y_val_label.add_theme_font_size_override("font_size", int(round(12.0 * font_scale)))
	_puck_count_label.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_morph_a_lbl.add_theme_font_size_override("font_size", int(round(12.0 * font_scale)))
	_morph_b_lbl.add_theme_font_size_override("font_size", int(round(12.0 * font_scale)))
	_morph_pct_label.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_morph_y_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_morph_a_option.custom_minimum_size.x = round(154.0 * (1.0 + _ui_size_tier * 0.12))
	_morph_b_option.custom_minimum_size.x = round(154.0 * (1.0 + _ui_size_tier * 0.12))
	_morph_y_option.custom_minimum_size.x = round(114.0 * (1.0 + _ui_size_tier * 0.10))
	_prog_status_label.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_top_bpm_label.add_theme_font_size_override("font_size", int(round(13.0 * font_scale)))
	_oct_val_label.add_theme_font_size_override("font_size", int(round(12.0 * font_scale)))
	_sidechain_gr_label.add_theme_font_size_override("font_size", int(round(10.0 * font_scale)))
	_res_sweep_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_res_sweep_live_label.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_res_sweep_live_label.custom_minimum_size.x = round(90.0 * font_scale)
	_res_sweep_monitor.custom_minimum_size = Vector2(round(54.0 * s), round(30.0 * (1.0 + _ui_size_tier * 0.08)))
	_bus_comp_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_bus_comp_preset_option.custom_minimum_size.x = round(96.0 * (1.0 + _ui_size_tier * 0.06))
	_master_comp_meter.custom_minimum_size = Vector2(round(196.0 * (1.0 + _ui_size_tier * 0.04)), 34.0)
	_master_out_lbl.add_theme_font_size_override("font_size", int(round(11.0 * font_scale)))
	_master_limiter_meter.custom_minimum_size = Vector2(round(236.0 * (1.0 + _ui_size_tier * 0.04)), 34.0)
	_hint_label.add_theme_font_size_override("font_size", int(round(13.0 * font_scale)))
	if _mic_status_lbl != null:
		_mic_status_lbl.add_theme_font_size_override("font_size", int(round(12.0 * font_scale)))
	if _mic_status_dot != null:
		_mic_status_dot.add_theme_font_size_override("font_size", int(round(13.0 * font_scale)))
	if _mic_level_bar != null:
		_mic_level_bar.custom_minimum_size = Vector2(round(48.0 * s), round(6.0 * font_scale))

	# Scale slider labels & touch height
	var sl_font := int(round(11.0 * font_scale))
	var sl_min_h := 16.0 if _ui_size_tier == 0 else (18.0 if _ui_size_tier == 1 else 20.0)
	for key in _sliders:
		var entry: Dictionary = _sliders[key]
		(entry["lbl"] as Label).add_theme_font_size_override("font_size", sl_font)
		(entry["val"] as Label).add_theme_font_size_override("font_size", sl_font)
		(entry["slider"] as HSlider).custom_minimum_size.y = sl_min_h

	# Scale custom interactive rack widgets proportionally
	_tuner.custom_minimum_size = Vector2(118.0 if _ui_size_tier == 0 else round(156.0 * (1.0 + (_ui_size_tier * 0.08))), round(34.0 * (1.0 + _ui_size_tier * 0.10)))
	if _tuner_panel != null:
		_tuner_panel.set_ui_scale(s, font_scale)
	if _midi_panel != null:
		_midi_panel.set_ui_scale(s, font_scale)
	if _spectrum_eq_bar != null:
		_spectrum_eq_bar.set_ui_scale(s, font_scale)
		if _ui_size_tier > 0:
			_spectrum_eq_bar.custom_minimum_size.y = 34.0 if _ui_size_tier == 1 else 30.0
	_gyro_radar.custom_minimum_size = Vector2(round(38.0 * s), round(38.0 * s))
	_spatial_pad.custom_minimum_size = Vector2(round(78.0 * (1.0 + _ui_size_tier * 0.10)), 64.0)
	if _page_fx != null:
		_page_fx.add_theme_constant_override("separation", 4 if _ui_size_tier == 0 else 2)
	_mood_input.custom_minimum_size.y = round(28.0 * s)

	_refresh_ui_state()
	_update_playfield_offsets()
	if show_toast:
		_show_status_toast(UI_SIZE_TOASTS[_ui_size_tier], 2.0, _accent_color)


func _build_dynamic_controls() -> void:
	# Expanded 168+ Curated Preset Sound Bank + Pop-Up Browser Modal
	_rebuild_all_bank_presets()

	_preset_browser = PresetBrowserModal.new()
	add_child(_preset_browser)
	_preset_browser.setup(_font_bold, _font_reg, _font_mono, _accent_color)
	_preset_browser.preset_selected.connect(func(idx: int) -> void:
		_apply_sound_bank_by_index(idx, true)
	)
	_preset_browser.save_preset_requested.connect(_on_save_custom_preset)
	_preset_browser.delete_user_preset_requested.connect(_on_delete_user_preset)
	_preset_browser.favorite_toggled.connect(_on_toggle_favorite_preset)
	_preset_browser.audition_requested.connect(func() -> void:
		_synth.trigger_audition_chord()
	)
	_preset_browser.mutate_requested.connect(func() -> void:
		_play_click()
		_synth.mutate_current_patch()
		_synth.trigger_audition_chord()
		_bank_desc_label.text = "Mutated Patch · Save in Browser to Keep"
		_refresh_ui_state()
	)
	_preset_browser.closed.connect(func() -> void:
		_play_click()
		_refresh_ui_state()
	)

	_stem_modal = StemExportModal.new()
	add_child(_stem_modal)
	_stem_modal.setup(_font_bold, _font_reg, _font_mono, _accent_color)
	_stem_modal.export_requested.connect(_on_stem_export_requested)
	_stem_modal.closed.connect(func() -> void:
		_play_click()
		_refresh_ui_state()
	)
	_stem_exporter.export_progress.connect(func(cur_idx: int, tot: int, msg: String) -> void:
		if _stem_modal != null:
			_stem_modal.set_progress(cur_idx, tot, msg)
	)

	# Dedicated Floating Real-Time Chromatic Pitch Tuner Display Module
	_tuner_panel = ChromaticTunerPanel.new()
	add_child(_tuner_panel)
	_tuner_panel.setup(_font_bold, _font_reg, _font_mono, _accent_color)
	_tuner_panel.set_a4_reference(_tuner_a4_ref)
	_tuner_panel.closed.connect(func() -> void:
		_play_click()
		_tuner.set_panel_open(false)
	)
	_tuner_panel.a4_ref_changed.connect(func(a4_hz: float) -> void:
		_play_click()
		_tuner_a4_ref = a4_hz
		_tuner.set_a4_reference(a4_hz)
		_show_status_toast("Tuner Reference: A4 = %d Hz" % int(round(a4_hz)), 1.8, _accent_color)
	)
	_tuner.tuner_clicked.connect(func() -> void:
		_play_click()
		if _tuner_panel != null:
			_tuner_panel.toggle_open()
			_tuner.set_panel_open(_tuner_panel.is_open())
	)

	# Dedicated Floating Web MIDI Input Drawer
	_midi_panel = MidiInputPanel.new()
	add_child(_midi_panel)
	_midi_panel.setup(_midi_in, _font_bold, _font_reg, _font_mono, _accent_color)
	_midi_panel.closed.connect(func() -> void:
		_play_click()
		_refresh_ui_state()
	)
	_midi_panel.scan_requested.connect(func() -> void:
		_play_click()
		_midi_in.request_access()
		_show_status_toast("Scanning for MIDI devices...", 1.8, Color(0.14, 1.0, 0.72))
	)
	_midi_panel.panic_requested.connect(func() -> void:
		_play_click()
		_midi_in.panic_all_notes_off(true)
		_synth.clear_drone_voices()
		_show_status_toast("MIDI PANIC · All Notes Off", 1.8, Color(1.0, 0.68, 0.16))
	)
	_midi_in_btn.pressed.connect(func() -> void:
		_play_click()
		if _midi_in.status == MidiInputManager.Status.OFF or _midi_in.status == MidiInputManager.Status.DENIED:
			_midi_in.request_access()
		if _midi_panel != null:
			_midi_panel.toggle_open()
		_refresh_ui_state()
	)
	_midi_in.state_changed.connect(func() -> void:
		if _midi_panel != null:
			_midi_panel.refresh_from_manager()
		_refresh_ui_state()
	)
	_midi_in.devices_changed.connect(func() -> void:
		var dev_n := _midi_in.get_device_count()
		if dev_n > _prev_midi_dev_count:
			var newest: Dictionary = _midi_in.devices[dev_n - 1]
			_show_status_toast("MIDI CONNECTED · %s" % str(newest.get("name", "Controller")), 2.6, Color(0.14, 1.0, 0.72))
		elif dev_n < _prev_midi_dev_count and _prev_midi_dev_count > 0:
			_show_status_toast("MIDI DEVICE DISCONNECTED", 2.2, Color(1.0, 0.68, 0.16))
		_prev_midi_dev_count = dev_n
		if _midi_panel != null:
			_midi_panel.refresh_from_manager()
		_refresh_ui_state()
	)
	_midi_in.cc_param_changed.connect(func(param_key: String, norm_val: float) -> void:
		if param_key == "cutoff" and _focus_active_slider_key != "cutoff":
			_set_slider_val("cutoff", norm_val, "%d%%" % int(round(norm_val * 100.0)))
		elif param_key == "res" and _focus_active_slider_key != "res":
			_set_slider_val("res", norm_val, "%d%%" % int(round(norm_val * 100.0)))
	)

	# Custom Glowing Color Palette Theme selector
	_palette_option.clear()
	for i in range(SynthPresets.COLOR_PALETTES.size()):
		var pal: Dictionary = SynthPresets.COLOR_PALETTES[i]
		_palette_option.add_item(str(pal.get("name", "Theme")), i)
	_palette_option.select(0)

	# XY Performance Pad Axis Parameter Selectors
	_x_axis_option.clear()
	_y_axis_option.clear()
	for pdef in XyPerformancePad.PARAM_DEFS:
		var pname := str(pdef["name"])
		var pid := int(pdef["id"])
		_x_axis_option.add_item(pname, pid)
		_y_axis_option.add_item(pname, pid)
	_x_axis_option.select(_x_axis_option.get_item_index(SynthEngine.XyParam.FILTER_CUTOFF))
	_y_axis_option.select(_y_axis_option.get_item_index(SynthEngine.XyParam.RESONANCE))
	_morph_y_option.clear()
	for mdef in XyPerformancePad.MORPH_Y_DEFS:
		_morph_y_option.add_item(str(mdef["name"]), int(mdef["id"]))
	_morph_y_option.select(_morph_y_option.get_item_index(SynthEngine.MorphYTarget.BRIGHTNESS))
	# 8 Synth Presets
	for i in range(SynthPresets.PRESETS.size()):
		var p: Dictionary = SynthPresets.PRESETS[i]
		var btn := Button.new()
		btn.text = str(p["name"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = str(p["full_name"])
		var idx := i
		btn.pressed.connect(func() -> void:
			_apply_preset_by_index(idx, true)
		)
		_preset_box.add_child(btn)
		_preset_buttons.append(btn)

	# Waveforms
	for i in range(SynthPresets.WAVEFORM_NAMES.size()):
		var btn := Button.new()
		btn.text = SynthPresets.WAVEFORM_NAMES[i]
		btn.focus_mode = Control.FOCUS_NONE
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.waveform = idx
			_refresh_ui_state()
		)
		_wave_box.add_child(btn)
		_wave_buttons.append(btn)

	# Master Root Key (12 Chromatic) & Modality / Scale (11 Scales) Selectors
	_key_option = OptionButton.new()
	_key_option.focus_mode = Control.FOCUS_NONE
	_key_option.custom_minimum_size = Vector2(78, 0)
	_key_option.fit_to_longest_item = false
	_key_option.tooltip_text = "Select Master Root Key (C..B) for Synth Pads, Laser Harp, Launch Pads & Arpeggiator"
	for ki in range(SynthPresets.NOTE_NAMES.size()):
		_key_option.add_item("KEY: %s" % SynthPresets.NOTE_NAMES[ki], ki)
	_key_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		_synth.root_semitone = posmod(idx, 12)
		_synth.refresh_voice_pitches()
		_refresh_ui_state()
	)
	_scale_box.add_child(_key_option)

	_scale_option = OptionButton.new()
	_scale_option.focus_mode = Control.FOCUS_NONE
	_scale_option.custom_minimum_size = Vector2(114, 0)
	_scale_option.fit_to_longest_item = false
	_scale_option.tooltip_text = "Select Modality / Scale for Synth Pads, Laser Harp, Launch Pads & Arpeggiator"
	for si in range(SynthPresets.SCALE_NAMES.size()):
		_scale_option.add_item(SynthPresets.SCALE_NAMES[si], si)
	_scale_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		_synth.scale_mode = clampi(idx, 0, SynthPresets.SCALE_NAMES.size() - 1)
		_synth.refresh_voice_pitches()
		_refresh_ui_state()
	)
	_scale_box.add_child(_scale_option)

	# 4-Pole Resonant Multimode Analog Ladder Filter Modes (LP / HP / BP)
	var filter_defs := [
		["LP", SynthPresets.FilterMode.LOWPASS, "4-Pole 24dB Analog Ladder Low-Pass Filter"],
		["HP", SynthPresets.FilterMode.HIGHPASS, "4-Pole 24dB Analog Ladder High-Pass Filter"],
		["BP", SynthPresets.FilterMode.BANDPASS, "4-Pole Resonant Analog Ladder Band-Pass Filter"],
	]
	for fd in filter_defs:
		var btn := Button.new()
		btn.text = str(fd[0])
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = str(fd[2])
		var mode_id := int(fd[1])
		btn.set_meta("filter_mode", mode_id)
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.filter_mode = mode_id
			_refresh_ui_state()
		)
		_filter_box.add_child(btn)
		_filter_buttons.append(btn)

	# OSC / FLT / ENV Sliders
	_add_slider_control(_osc_sliders_box, "sub", "SUB OSC", 0.0, 1.0, 0.01, _synth.sub_level, func(v: float) -> void:
		_synth.sub_level = v
		_set_slider_text("sub", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_osc_sliders_box, "detune", "UNISON", 0.0, 1.0, 0.01, _synth.detune, func(v: float) -> void:
		_synth.detune = v
		_set_slider_text("detune", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_osc_sliders_box, "cutoff", "CUTOFF", 0.0, 1.0, 0.01, _synth.filter_cutoff, func(v: float) -> void:
		_synth.filter_cutoff = v
		_set_slider_text("cutoff", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_osc_sliders_box, "res", "RES", 0.0, 1.0, 0.01, _synth.filter_res, func(v: float) -> void:
		_synth.filter_res = v
		_set_slider_text("res", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_osc_sliders_box, "fenv", "FLT ENV", 0.0, 1.0, 0.01, _synth.filter_env_amt, func(v: float) -> void:
		_synth.filter_env_amt = v
		_set_slider_text("fenv", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_osc_sliders_box, "glide", "GLIDE", 0.0, 1.0, 0.01, _synth.glide_amount, func(v: float) -> void:
		_synth.glide_amount = v
		_set_slider_text("glide", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_osc_sliders_box, "atk", "ATTACK", 0.005, 0.60, 0.005, _synth.env_attack, func(v: float) -> void:
		_synth.env_attack = v
		_set_slider_text("atk", "%dms" % int(round(v * 1000.0)))
	)
	_add_slider_control(_osc_sliders_box, "rel", "RELEASE", 0.04, 1.40, 0.02, _synth.env_release, func(v: float) -> void:
		_synth.env_release = v
		_set_slider_text("rel", "%dms" % int(round(v * 1000.0)))
	)

	# Dual-LFO Modulation Matrix (LFO 1 & LFO 2: Waveform, Rate/Sync, Cutoff, Pitch, Stereo Pan)
	for i in range(SynthEngine.LFO_WAVE_NAMES.size()):
		var b1 := Button.new()
		b1.text = SynthEngine.LFO_WAVE_NAMES[i]
		b1.focus_mode = Control.FOCUS_NONE
		var wf_i := i
		b1.pressed.connect(func() -> void:
			_play_click()
			_synth.lfo1_waveform = wf_i
			if not _synth.lfo1_enabled:
				_synth.lfo1_enabled = true
			_refresh_ui_state()
		)
		_lfo1_wave_box.add_child(b1)
		_lfo1_wave_buttons.append(b1)

		var b2 := Button.new()
		b2.text = SynthEngine.LFO_WAVE_NAMES[i]
		b2.focus_mode = Control.FOCUS_NONE
		b2.pressed.connect(func() -> void:
			_play_click()
			_synth.lfo2_waveform = wf_i
			if not _synth.lfo2_enabled:
				_synth.lfo2_enabled = true
			_refresh_ui_state()
		)
		_lfo2_wave_box.add_child(b2)
		_lfo2_wave_buttons.append(b2)

	_add_slider_control(_lfo1_sliders_box, "lfo1_rate", "RATE", 0.0, 1.0, 0.01, _lfo_hz_to_norm(_synth.lfo1_rate_hz), func(v: float) -> void:
		if _synth.lfo1_sync:
			var div_i := clampi(int(round(v * float(SynthEngine.LFO_SYNC_NAMES.size() - 1))), 0, SynthEngine.LFO_SYNC_NAMES.size() - 1)
			_synth.lfo1_sync_div = div_i
			_set_slider_text("lfo1_rate", SynthEngine.LFO_SYNC_NAMES[div_i])
		else:
			var hz := _lfo_norm_to_hz(v)
			_synth.lfo1_rate_hz = hz
			_set_slider_text("lfo1_rate", "%.1fHz" % hz)
	)
	_add_slider_control(_lfo1_sliders_box, "lfo1_cut", "CUTOFF", 0.0, 1.0, 0.01, _synth.lfo1_to_cutoff, func(v: float) -> void:
		_synth.lfo1_to_cutoff = v
		_set_slider_text("lfo1_cut", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_lfo1_sliders_box, "lfo1_pitch", "PITCH", 0.0, 1.0, 0.01, _synth.lfo1_to_pitch, func(v: float) -> void:
		_synth.lfo1_to_pitch = v
		_set_slider_text("lfo1_pitch", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_lfo1_sliders_box, "lfo1_pan", "PAN", 0.0, 1.0, 0.01, _synth.lfo1_to_pan, func(v: float) -> void:
		_synth.lfo1_to_pan = v
		_set_slider_text("lfo1_pan", "%d%%" % int(round(v * 100.0)))
	)

	_add_slider_control(_lfo2_sliders_box, "lfo2_rate", "RATE", 0.0, 1.0, 0.01, _lfo_hz_to_norm(_synth.lfo2_rate_hz), func(v: float) -> void:
		if _synth.lfo2_sync:
			var div_i := clampi(int(round(v * float(SynthEngine.LFO_SYNC_NAMES.size() - 1))), 0, SynthEngine.LFO_SYNC_NAMES.size() - 1)
			_synth.lfo2_sync_div = div_i
			_set_slider_text("lfo2_rate", SynthEngine.LFO_SYNC_NAMES[div_i])
		else:
			var hz := _lfo_norm_to_hz(v)
			_synth.lfo2_rate_hz = hz
			_set_slider_text("lfo2_rate", "%.1fHz" % hz)
	)
	_add_slider_control(_lfo2_sliders_box, "lfo2_cut", "CUTOFF", 0.0, 1.0, 0.01, _synth.lfo2_to_cutoff, func(v: float) -> void:
		_synth.lfo2_to_cutoff = v
		_set_slider_text("lfo2_cut", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_lfo2_sliders_box, "lfo2_pitch", "PITCH", 0.0, 1.0, 0.01, _synth.lfo2_to_pitch, func(v: float) -> void:
		_synth.lfo2_to_pitch = v
		_set_slider_text("lfo2_pitch", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_lfo2_sliders_box, "lfo2_pan", "PAN", 0.0, 1.0, 0.01, _synth.lfo2_to_pan, func(v: float) -> void:
		_synth.lfo2_to_pan = v
		_set_slider_text("lfo2_pan", "%d%%" % int(round(v * 100.0)))
	)

	# ARP Modes, Rates, Octaves, Latch, Swing & Chord Modes
	for i in range(SynthPresets.ARP_MODE_NAMES.size()):
		var btn := Button.new()
		btn.text = SynthPresets.ARP_MODE_NAMES[i]
		btn.focus_mode = Control.FOCUS_NONE
		match i:
			SynthPresets.ArpMode.UP:
				btn.tooltip_text = "Up Arp: Ascending Pitch Order Across Octave Span"
			SynthPresets.ArpMode.DOWN:
				btn.tooltip_text = "Down Arp: Descending Pitch Order Across Octave Span"
			SynthPresets.ArpMode.UP_DOWN:
				btn.tooltip_text = "Up-Down Arp: Ping-Pong Ascending Then Descending"
			SynthPresets.ArpMode.RANDOM:
				btn.tooltip_text = "Random Arp: Stochastic Note Selection from Active Chord/MIDI Pool"
			SynthPresets.ArpMode.CONVERGENT:
				btn.tooltip_text = "Convergent Arp: Outside-In Alternating from Lowest & Highest Notes Toward Center"
			SynthPresets.ArpMode.CHORD_STAB:
				btn.tooltip_text = "Chord Stab: Rhythmic Full-Chord Pulses Across Octave Span"
			SynthPresets.ArpMode.GENERATIVE:
				btn.tooltip_text = "Intelligent Generative Arp: Evolves Chords & Voicings from Touch Velocity & Tilt"
			SynthPresets.ArpMode.DIVERGENT:
				btn.tooltip_text = "Divergent Arp: Inside-Out Radiating from Center Notes Toward Outer Extremes"
			SynthPresets.ArpMode.ORDER:
				btn.tooltip_text = "As-Played Order: Arpeggiates Held MIDI Keyboard or Multi-Touch Notes in Press Order"
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.arp_mode = idx
			_synth.arp_enabled = true
			_refresh_ui_state()
		)
		_arp_mode_box.add_child(btn)
		_arp_mode_buttons.append(btn)

	for i in range(SynthPresets.ARP_RATE_NAMES.size()):
		var btn := Button.new()
		btn.text = SynthPresets.ARP_RATE_NAMES[i]
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = "Arpeggiator Clock Division: %s" % SynthPresets.ARP_RATE_NAMES[i]
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.arp_rate = idx
			_refresh_ui_state()
		)
		_arp_rate_box.add_child(btn)
		_arp_rate_buttons.append(btn)

	for oct_i in range(1, 4):
		var btn := Button.new()
		btn.text = "%dO" % oct_i
		btn.focus_mode = Control.FOCUS_NONE
		var span := oct_i
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.arp_octaves = span
			_refresh_ui_state()
		)
		_arp_oct_box.add_child(btn)
		_arp_oct_buttons.append(btn)

	_arp_latch_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.set_arp_latch(not _synth.arp_latch)
		if _synth.arp_latch:
			_synth.arp_enabled = true
		_refresh_ui_state()
	)

	# Quick Key & Modality selectors directly inside ARP/CHORD rack
	var arp_top_row := _arp_latch_btn.get_parent()
	if arp_top_row != null:
		_arp_key_option = OptionButton.new()
		_arp_key_option.focus_mode = Control.FOCUS_NONE
		_arp_key_option.custom_minimum_size = Vector2(72, 0)
		_arp_key_option.fit_to_longest_item = false
		_arp_key_option.tooltip_text = "Arpeggiator & Synth Master Key (C..B)"
		for ki in range(SynthPresets.NOTE_NAMES.size()):
			_arp_key_option.add_item("KEY:%s" % SynthPresets.NOTE_NAMES[ki], ki)
		_arp_key_option.item_selected.connect(func(idx: int) -> void:
			_play_click()
			_synth.root_semitone = posmod(idx, 12)
			_synth.refresh_voice_pitches()
			_refresh_ui_state()
		)
		arp_top_row.add_child(_arp_key_option)

		_arp_scale_option = OptionButton.new()
		_arp_scale_option.focus_mode = Control.FOCUS_NONE
		_arp_scale_option.custom_minimum_size = Vector2(102, 0)
		_arp_scale_option.fit_to_longest_item = false
		_arp_scale_option.tooltip_text = "Arpeggiator & Synth Modality / Scale"
		for si in range(SynthPresets.SCALE_NAMES.size()):
			_arp_scale_option.add_item(SynthPresets.SCALE_NAMES[si], si)
		_arp_scale_option.item_selected.connect(func(idx: int) -> void:
			_play_click()
			_synth.scale_mode = clampi(idx, 0, SynthPresets.SCALE_NAMES.size() - 1)
			_synth.refresh_voice_pitches()
			_refresh_ui_state()
		)
		arp_top_row.add_child(_arp_scale_option)

	# BPM-Locked Chord Memory & 8-Pad Multi-Trigger Strip inside ARP/CHORD rack
	var cm_ctrl_row := HBoxContainer.new()
	cm_ctrl_row.name = "ChordMemCtrlRow"
	cm_ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cm_ctrl_row.add_theme_constant_override("separation", 4)
	_page_arp.add_child(cm_ctrl_row)

	_cm_enable_btn = Button.new()
	_cm_enable_btn.text = "CHORD MEM"
	_cm_enable_btn.focus_mode = Control.FOCUS_NONE
	_cm_enable_btn.tooltip_text = "Enable 1-Touch Chord Memory on Synth Pads & MIDI IN (Feeds Arpeggiator & Sidechain)"
	_cm_enable_btn.pressed.connect(func() -> void:
		_play_click()
		_chord_mem.enabled = not _chord_mem.enabled
		if not _chord_mem.enabled:
			_chord_mem.stop_all()
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_enable_btn)

	_cm_learn_btn = Button.new()
	_cm_learn_btn.text = "LEARN"
	_cm_learn_btn.focus_mode = Control.FOCUS_NONE
	_cm_learn_btn.tooltip_text = "Capture / Learn Held Synth or MIDI Notes into the Selected Chord Slot"
	_cm_learn_btn.pressed.connect(func() -> void:
		_play_click()
		var cap := _chord_mem.capture_held_or_buffer(_chord_mem.selected_slot)
		if bool(cap.get("ok", false)):
			_show_status_toast("● CAPTURED SLOT %d: %s" % [_chord_mem.selected_slot + 1, str(cap.get("label", ""))], 2.2, Color(0.18, 1.0, 0.78))
		else:
			_chord_mem.learn_armed = not _chord_mem.learn_armed
			if _chord_mem.learn_armed:
				_show_status_toast("CHORD LEARN ARMED · HOLD 2+ NOTES ON SYNTH OR MIDI", 2.6, Color(1.0, 0.72, 0.22))
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_learn_btn)

	_cm_auto_btn = Button.new()
	_cm_auto_btn.text = "AUTO"
	_cm_auto_btn.focus_mode = Control.FOCUS_NONE
	_cm_auto_btn.tooltip_text = "Auto-Cycle Chord Memory Progression Locked to Master BPM"
	_cm_auto_btn.pressed.connect(func() -> void:
		_play_click()
		_chord_mem.set_auto_cycle(not _chord_mem.auto_cycle)
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_auto_btn)

	_cm_quant_btn = Button.new()
	_cm_quant_btn.text = "Q:1-BAR"
	_cm_quant_btn.focus_mode = Control.FOCUS_NONE
	_cm_quant_btn.tooltip_text = "Cycle BPM Quantization (1-BAR / 1/2-BAR / 1-BEAT / FREE)"
	_cm_quant_btn.pressed.connect(func() -> void:
		_play_click()
		_chord_mem.quantize_mode = (_chord_mem.quantize_mode + 1) % ChordMemoryEngine.QUANTIZE_NAMES.size()
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_quant_btn)

	_cm_vl_btn = Button.new()
	_cm_vl_btn.text = "VL"
	_cm_vl_btn.focus_mode = Control.FOCUS_NONE
	_cm_vl_btn.tooltip_text = "Toggle Smart Voice-Leading Smoothing Between Consecutive Chords"
	_cm_vl_btn.pressed.connect(func() -> void:
		_play_click()
		_chord_mem.voice_leading = not _chord_mem.voice_leading
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_vl_btn)

	_cm_bass_btn = Button.new()
	_cm_bass_btn.text = "BASS"
	_cm_bass_btn.focus_mode = Control.FOCUS_NONE
	_cm_bass_btn.tooltip_text = "Toggle Sub-Octave Bass-Root Doubling"
	_cm_bass_btn.pressed.connect(func() -> void:
		_play_click()
		_chord_mem.bass_double = not _chord_mem.bass_double
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_bass_btn)

	_cm_inv_btn = Button.new()
	_cm_inv_btn.text = "INV:0"
	_cm_inv_btn.focus_mode = Control.FOCUS_NONE
	_cm_inv_btn.tooltip_text = "Cycle Chord Voicing Inversion (0..3)"
	_cm_inv_btn.pressed.connect(func() -> void:
		_play_click()
		_chord_mem.global_inversion = (_chord_mem.global_inversion + 1) % 4
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_inv_btn)

	_cm_strum_btn = Button.new()
	_cm_strum_btn.text = "STRUM:14ms"
	_cm_strum_btn.focus_mode = Control.FOCUS_NONE
	_cm_strum_btn.tooltip_text = "Cycle Chord Strum / Humanize Spread (0 / 14 / 28 / 48 ms)"
	_cm_strum_btn.pressed.connect(func() -> void:
		_play_click()
		var cur_i := 0
		for si in range(ChordMemoryEngine.STRUM_PRESETS_MS.size()):
			if absf(ChordMemoryEngine.STRUM_PRESETS_MS[si] - _chord_mem.strum_ms) < 2.0:
				cur_i = si
				break
		_chord_mem.strum_ms = ChordMemoryEngine.STRUM_PRESETS_MS[(cur_i + 1) % ChordMemoryEngine.STRUM_PRESETS_MS.size()]
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_strum_btn)

	_cm_bank_option = OptionButton.new()
	_cm_bank_option.focus_mode = Control.FOCUS_NONE
	_cm_bank_option.custom_minimum_size = Vector2(118, 0)
	_cm_bank_option.fit_to_longest_item = false
	_cm_bank_option.tooltip_text = "Select Curated Chord Memory Bank (or Diatonic Key Auto-Chords)"
	for bi in range(ChordMemoryEngine.BANK_NAMES.size()):
		_cm_bank_option.add_item(ChordMemoryEngine.BANK_NAMES[bi], bi)
	_cm_bank_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		_chord_mem.load_bank(idx, true)
		_refresh_ui_state()
	)
	cm_ctrl_row.add_child(_cm_bank_option)

	var cm_pads_row := HBoxContainer.new()
	cm_pads_row.name = "ChordMemPadsRow"
	cm_pads_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cm_pads_row.add_theme_constant_override("separation", 4)
	_page_arp.add_child(cm_pads_row)

	_cm_slot_buttons.clear()
	for slot_i in range(ChordMemoryEngine.SLOT_COUNT):
		var sbtn := Button.new()
		sbtn.text = "%d:Cm9" % (slot_i + 1)
		sbtn.focus_mode = Control.FOCUS_NONE
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.tooltip_text = "Tap to Trigger Chord Slot %d (BPM-Quantized; Right-Click to Select Only)" % (slot_i + 1)
		var captured_i := slot_i
		sbtn.pressed.connect(func() -> void:
			_play_click()
			if _chord_mem.active_slot == captured_i and not _chord_mem.auto_cycle and _chord_mem.queued_slot == -1:
				_chord_mem.stop_all()
			else:
				_chord_mem.trigger_slot(captured_i, false, 0.86, "cm_pad")
			_refresh_ui_state()
		)
		cm_pads_row.add_child(sbtn)
		_cm_slot_buttons.append(sbtn)

	for i in range(SynthPresets.CHORD_NAMES.size()):
		var btn := Button.new()
		btn.text = SynthPresets.CHORD_NAMES[i]
		btn.focus_mode = Control.FOCUS_NONE
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.chord_mode = idx
			_refresh_ui_state()
		)
		_chord_box.add_child(btn)
		_chord_buttons.append(btn)

	# Arpeggiator Gate Length (15% .. 98%) & Sample-Accurate Swing (0% .. 35%) Sliders
	_add_slider_control(_arp_gate_box, "arp_gate", "GATE", 0.15, 0.98, 0.01, _synth.arp_gate_length, func(v: float) -> void:
		_synth.arp_gate_length = v
		_set_slider_text("arp_gate", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_arp_swing_box, "arp_swing", "SWING", 0.0, 0.35, 0.01, _synth.arp_swing, func(v: float) -> void:
		_synth.arp_swing = v
		_set_slider_text("arp_swing", "%d%%" % int(round(v * 100.0)))
	)

	# Step Sequencer Row 2: Clock Division (1/4..1/32 + Triplets), Gate, Swing & Live MIDI Sync Mode
	for i in range(SynthPresets.ARP_RATE_NAMES.size()):
		var btn := Button.new()
		btn.text = SynthPresets.ARP_RATE_NAMES[i]
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = "Step Sequencer Clock Division: %s" % SynthPresets.ARP_RATE_NAMES[i]
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_click()
			_step_seq.set_clock_div(idx)
			_refresh_ui_state()
		)
		_seq_rate_box.add_child(btn)
		_seq_rate_buttons.append(btn)

	_add_slider_control(_seq_gate_box, "seq_gate", "GATE", 0.15, 0.98, 0.01, _step_seq.gate_length, func(v: float) -> void:
		_step_seq.set_gate_length(v)
		_set_slider_text("seq_gate", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_seq_swing_box, "seq_swing", "SWING", 0.0, 0.35, 0.01, _step_seq.swing, func(v: float) -> void:
		_step_seq.set_swing(v)
		if _step_seq.clock_div == SynthPresets.ArpRate.SIXTEENTH:
			_beat.swing = v
			_set_slider_val("swing", _beat.swing, "%d%%" % int(round(_beat.swing * 100.0)))
		_set_slider_text("seq_swing", "%d%%" % int(round(v * 100.0)))
	)
	_seq_midi_mode_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.cycle_midi_seq_mode()
		_refresh_ui_state()
	)

	# Smart Chord Progression Generator (OFF, MAJOR, MINOR, JAZZ, CYBER, DREAM, COSMIC)
	for i in range(SynthPresets.CHORD_PROGRESSIONS.size()):
		var prog: Dictionary = SynthPresets.CHORD_PROGRESSIONS[i]
		var btn := Button.new()
		btn.text = str(prog["name"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = str(prog["full_name"])
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.set_chord_progression(idx)
			_refresh_ui_state()
		)
		_chord_prog_box.add_child(btn)
		_chord_prog_buttons.append(btn)

	_smart_chord_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.set_smart_chord_enabled(not _synth.is_smart_chord_active())
		_refresh_ui_state()
	)
	_prog_step_mode_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.set_prog_step_mode(1 if _synth.prog_step_mode == 0 else 0)
		_refresh_ui_state()
	)
	_prog_gen_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.generate_next_progression()
		_refresh_ui_state()
	)

	# 3D Spatial Room Reverb Module (ON/OFF + ROOM / HALL / CAVERN / COSMIC + Room Size / Damping / Stereo Width / Mix)
	_reverb_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.reverb_enabled = not _synth.reverb_enabled
		if _synth.reverb_enabled:
			if _synth.reverb_preset == SynthPresets.ReverbPreset.OFF:
				_synth.set_reverb_preset(SynthPresets.ReverbPreset.HALL, false)
			if _synth.reverb_mix < 0.02:
				_synth.reverb_mix = 0.35
		_refresh_ui_state()
	)
	for i in range(SynthPresets.REVERB_PRESETS.size()):
		if i == SynthPresets.ReverbPreset.OFF:
			continue
		var rp: Dictionary = SynthPresets.REVERB_PRESETS[i]
		var btn := Button.new()
		btn.text = str(rp["name"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = "%s (Updates Room Size, Damping & Stereo Width)" % str(rp["full_name"])
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.set_reverb_preset(idx, false)
			if _synth.reverb_mix < 0.02:
				_synth.reverb_mix = 0.35
			_refresh_ui_state()
		)
		_reverb_preset_box.add_child(btn)
		_reverb_preset_buttons.append(btn)

	_add_slider_control(_reverb_sliders_box, "rev_room", "ROOM SIZE", 0.0, 1.0, 0.01, _synth.reverb_room_size, func(v: float) -> void:
		_synth.reverb_room_size = v
		if not _synth.reverb_enabled:
			_synth.reverb_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("rev_room", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_reverb_sliders_box, "rev_damp", "DAMPING", 0.0, 1.0, 0.01, _synth.reverb_damping, func(v: float) -> void:
		_synth.reverb_damping = v
		if not _synth.reverb_enabled:
			_synth.reverb_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("rev_damp", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_reverb_sliders_box, "rev_width", "ST WIDTH", 0.0, 2.0, 0.02, _synth.reverb_stereo_width, func(v: float) -> void:
		_synth.reverb_stereo_width = v
		if not _synth.reverb_enabled:
			_synth.reverb_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("rev_width", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_reverb_sliders_box, "reverb", "MIX", 0.0, 1.0, 0.01, _synth.reverb_mix, func(v: float) -> void:
		_synth.reverb_mix = v
		if v > 0.01 and (not _synth.reverb_enabled or _synth.reverb_preset == SynthPresets.ReverbPreset.OFF):
			if _synth.reverb_preset == SynthPresets.ReverbPreset.OFF:
				_synth.set_reverb_preset(SynthPresets.ReverbPreset.HALL, false)
			_synth.reverb_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("reverb", "%d%%" % int(round(v * 100.0)))
	)

	# Module Preset Selectors (each includes an explicit OFF / BYPASS preset)
	_osc_preset_option.clear()
	for i in range(SynthPresets.OSC_FLT_PRESETS.size()):
		_osc_preset_option.add_item(str(SynthPresets.OSC_FLT_PRESETS[i]["name"]), i)
	_osc_preset_option.select(1)

	_lfo_preset_option.clear()
	for i in range(SynthPresets.LFO_PRESETS.size()):
		_lfo_preset_option.add_item(str(SynthPresets.LFO_PRESETS[i]["name"]), i)
	_lfo_preset_option.select(1)

	_arp_preset_option.clear()
	for i in range(SynthPresets.ARP_MODULE_PRESETS.size()):
		_arp_preset_option.add_item(str(SynthPresets.ARP_MODULE_PRESETS[i]["name"]), i)
	_arp_preset_option.select(0)

	_vinyl_preset_option.clear()
	for i in range(SynthPresets.VINYL_PRESETS.size()):
		_vinyl_preset_option.add_item(str(SynthPresets.VINYL_PRESETS[i]["name"]), i)
	_vinyl_preset_option.select(0)

	_res_sweep_preset_option.clear()
	for i in range(SynthPresets.RES_SWEEP_PRESETS.size()):
		_res_sweep_preset_option.add_item(str(SynthPresets.RES_SWEEP_PRESETS[i]["name"]), i)
	_res_sweep_preset_option.select(0)

	_delay_preset_option.clear()
	for i in range(SynthPresets.DELAY_PRESETS.size()):
		_delay_preset_option.add_item(str(SynthPresets.DELAY_PRESETS[i]["name"]), i)
	_delay_preset_option.select(1)

	_bus_comp_preset_option.clear()
	for i in range(SynthPresets.BUS_COMP_PRESETS.size()):
		_bus_comp_preset_option.add_item(str(SynthPresets.BUS_COMP_PRESETS[i]["name"]), i)
	_bus_comp_preset_option.select(1)

	_master_preset_option.clear()
	for i in range(SynthPresets.MASTER_OUT_PRESETS.size()):
		_master_preset_option.add_item(str(SynthPresets.MASTER_OUT_PRESETS[i]["name"]), i)
	_master_preset_option.select(2)

	_beat_kit_option.clear()
	for i in range(BeatPresets.DRUM_KITS.size()):
		_beat_kit_option.add_item(str(BeatPresets.DRUM_KITS[i]["name"]), i)
	_beat_kit_option.select(0)

	# Master Tempo-Synced Stereo Delay Module (FREE / 1/4 / 1/8 / 1/8D / 1/16 + Mix / Fdbk / Damp / Time)
	for i in range(SynthEngine.DELAY_SYNC_NAMES.size()):
		var btn := Button.new()
		btn.text = SynthEngine.DELAY_SYNC_NAMES[i]
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = "Delay Subdivision: %s" % SynthEngine.DELAY_SYNC_NAMES[i]
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_click()
			_synth.delay_sync_mode = idx
			if not _synth.echo_enabled:
				_synth.echo_enabled = true
			_refresh_ui_state()
		)
		_delay_sync_box.add_child(btn)
		_delay_sync_buttons.append(btn)

	_add_slider_control(_delay_sliders_box, "echo", "MIX", 0.0, 1.0, 0.01, _synth.echo_mix, func(v: float) -> void:
		_synth.echo_mix = v
		if v > 0.01 and not _synth.echo_enabled:
			_synth.echo_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("echo", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_delay_sliders_box, "fdbk", "FDBK", 0.0, 0.85, 0.01, _synth.echo_feedback, func(v: float) -> void:
		_synth.echo_feedback = v
		_set_slider_text("fdbk", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_delay_sliders_box, "damp", "DAMP", 0.0, 1.0, 0.01, _synth.delay_damping, func(v: float) -> void:
		_synth.delay_damping = v
		_set_slider_text("damp", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_delay_sliders_box, "dtime", "TIME", 0.06, 1.00, 0.01, _synth.echo_time, func(v: float) -> void:
		_synth.echo_time = v
		if _synth.delay_sync_mode != SynthEngine.DelaySyncMode.FREE:
			_synth.delay_sync_mode = SynthEngine.DelaySyncMode.FREE
			_refresh_ui_state()
		else:
			_set_slider_text("dtime", "%dms" % int(round(v * 1000.0)))
	)

	# FX / Tone Sliders (7 roomy sliders)
	_add_slider_control(_fx_sliders_box, "drive", "DRIVE", 0.0, 1.0, 0.01, _synth.overdrive, func(v: float) -> void:
		_synth.overdrive = v
		_set_slider_text("drive", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_fx_sliders_box, "crush", "CRUSH", 0.0, 1.0, 0.01, _synth.bitcrush, func(v: float) -> void:
		_synth.bitcrush = v
		_set_slider_text("crush", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_fx_sliders_box, "warmth", "WARMTH", 0.0, 1.0, 0.01, _synth.vinyl_warmth, func(v: float) -> void:
		_synth.vinyl_warmth = v
		if v > 0.005 and not _synth.vinyl_enabled:
			_synth.vinyl_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("warmth", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_fx_sliders_box, "crackle", "CRACKLE", 0.0, 1.0, 0.01, _synth.vinyl_crackle, func(v: float) -> void:
		_synth.vinyl_crackle = v
		if v > 0.005 and not _synth.vinyl_enabled:
			_synth.vinyl_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("crackle", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_fx_sliders_box, "chorus", "CHORUS", 0.0, 1.0, 0.01, _synth.chorus_mix, func(v: float) -> void:
		_synth.chorus_mix = v
		_set_slider_text("chorus", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_fx_sliders_box, "wobble", "WOBBLE", 0.0, 1.0, 0.01, _synth.lfo_depth, func(v: float) -> void:
		_synth.lfo_depth = v
		_set_slider_text("wobble", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_fx_sliders_box, "gsens", "GYRO", 0.2, 2.5, 0.1, _gyro.sensitivity, func(v: float) -> void:
		_gyro.sensitivity = v
		_set_slider_text("gsens", "%.1fx" % v)
	)

	# Master Sidechain Compressor Sliders (Depth 0..100%, Release 50..750ms)
	_add_slider_control(_sidechain_sliders_row, "sc_depth", "DEPTH", 0.0, 1.0, 0.01, _synth.sidechain_depth, func(v: float) -> void:
		_synth.sidechain_depth = v
		if v > 0.005 and not _synth.sidechain_enabled:
			_synth.sidechain_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("sc_depth", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_sidechain_sliders_row, "sc_rel", "REL", 0.05, 0.75, 0.01, _synth.sidechain_release, func(v: float) -> void:
		_synth.sidechain_release = v
		_set_slider_text("sc_rel", "%dms" % int(round(v * 1000.0)))
	)

	# Master Spatial Stereo Width Slider (0% Mono .. 200% Ultra-Wide)
	_add_slider_control(_spatial_width_box, "width", "WIDTH", 0.0, 2.0, 0.02, _stereo_width, func(v: float) -> void:
		_stereo_width = v
		_sync_master_spatial()
		_set_slider_text("width", "%d%%" % int(round(v * 100.0)))
	)

	# Filter Resonance Sweep LFO Module Sliders: Rate (0.08..8.0 Hz log) & Depth (0..100%)
	_add_slider_control(_res_sweep_sliders_box, "res_sweep_rate", "RATE", 0.0, 1.0, 0.01, _res_sweep_hz_to_norm(_synth.res_sweep_rate), func(v: float) -> void:
		var hz := _res_sweep_norm_to_hz(v)
		_synth.res_sweep_rate = hz
		_set_slider_text("res_sweep_rate", "%.2fHz" % hz if hz < 1.0 else "%.1fHz" % hz)
	)
	_add_slider_control(_res_sweep_sliders_box, "res_sweep_depth", "DEPTH", 0.0, 1.0, 0.01, _synth.res_sweep_depth, func(v: float) -> void:
		_synth.res_sweep_depth = v
		if v > 0.01 and not _synth.res_sweep_enabled:
			_synth.res_sweep_enabled = true
			_refresh_ui_state()
		else:
			_set_slider_text("res_sweep_depth", "%d%%" % int(round(v * 100.0)))
	)

	# Master Bus Compressor Sliders: Threshold (-36..0 dB), Ratio (1.5..12:1), Attack (0.5..50 ms), Release (20..500 ms), Makeup (0..+18 dB)
	_add_slider_control(_bus_comp_sliders_box, "comp_thresh", "THRESH", -36.0, 0.0, 0.5, _master_comp_threshold_db, func(v: float) -> void:
		_master_comp_threshold_db = v
		_sync_master_compressor()
		_set_slider_text("comp_thresh", "%.1fdB" % v)
	)
	_add_slider_control(_bus_comp_sliders_box, "comp_ratio", "RATIO", 1.5, 12.0, 0.1, _master_comp_ratio, func(v: float) -> void:
		_master_comp_ratio = v
		_sync_master_compressor()
		_set_slider_text("comp_ratio", "%.1f:1" % v)
	)
	_add_slider_control(_bus_comp_sliders_box, "comp_attack", "ATK", 0.5, 50.0, 0.5, _master_comp_attack_ms, func(v: float) -> void:
		_master_comp_attack_ms = v
		_sync_master_compressor()
		_set_slider_text("comp_attack", "%.1fms" % v)
	)
	_add_slider_control(_bus_comp_sliders_box, "comp_release", "REL", 20.0, 500.0, 5.0, _master_comp_release_ms, func(v: float) -> void:
		_master_comp_release_ms = v
		_sync_master_compressor()
		_set_slider_text("comp_release", "%dms" % int(round(v)))
	)
	_add_slider_control(_bus_comp_sliders_box, "comp_makeup", "MAKEUP", 0.0, 18.0, 0.5, _master_comp_makeup_db, func(v: float) -> void:
		_master_comp_makeup_db = v
		_sync_master_compressor()
		_set_slider_text("comp_makeup", "%+.1fdB" % v)
	)

	# Master Output Rack Sliders: Tube Saturation Drive (0..100%), Input Gain (-12..+12 dB), Brickwall Ceiling (-6.0..-0.1 dB)
	_add_slider_control(_master_sliders_box, "tube_drive", "TUBE DRIVE", 0.0, 1.0, 0.01, _master_tube_drive, func(v: float) -> void:
		_master_tube_drive = v
		_sync_master_output()
		_set_slider_text("tube_drive", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_master_sliders_box, "in_gain", "IN GAIN", -12.0, 12.0, 0.5, _master_input_gain_db, func(v: float) -> void:
		_master_input_gain_db = v
		_sync_master_output()
		_set_slider_text("in_gain", "%+.1fdB" % v)
	)
	_add_slider_control(_master_sliders_box, "ceiling", "CEILING", -6.0, -0.1, 0.1, _master_ceiling_db, func(v: float) -> void:
		_master_ceiling_db = v
		_sync_master_output()
		_set_slider_text("ceiling", "%.1fdB" % v)
	)

	# Beat Pattern Preset Pills
	for i in range(BeatPresets.PATTERNS.size()):
		var pat: Dictionary = BeatPresets.PATTERNS[i]
		var btn := Button.new()
		btn.text = str(pat["name"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = str(pat["full_name"])
		var idx := i
		btn.pressed.connect(func() -> void:
			_play_preset_chime()
			_beat.apply_pattern(idx, true)
			_refresh_ui_state()
		)
		_beat_pattern_box.add_child(btn)
		_beat_pattern_buttons.append(btn)

	# Live Drum Trigger Pads & Synced Beat-Repeat Roll Buttons (1/8, 1/16, 1/32)
	var drum_defs := [
		["KICK", "kick"],
		["SNARE", "snare"],
		["CLAP", "clap"],
		["HAT", "hat_c"],
		["RIM", "rim"],
		["PERC", "perc"],
	]
	for d in drum_defs:
		var btn := Button.new()
		btn.text = str(d[0])
		btn.focus_mode = Control.FOCUS_NONE
		var drum_id := str(d[1])
		btn.button_down.connect(func() -> void:
			_beat.trigger_drum(drum_id, 1.0)
			_beat_playfield.trigger_visual_hit("hat" if drum_id == "hat_c" else drum_id)
		)
		_drum_pad_box.add_child(btn)

	_roll_8_btn = Button.new()
	_roll_8_btn.text = "1/8"
	_roll_8_btn.tooltip_text = "Hold: Synced 1/8 Stutter Roll"
	_roll_8_btn.focus_mode = Control.FOCUS_NONE
	_roll_8_btn.button_down.connect(func() -> void:
		_beat.ensure_audio_started()
		_beat.roll_mode = 1
		_refresh_ui_state()
	)
	_roll_8_btn.button_up.connect(func() -> void:
		if _beat.roll_mode == 1:
			_beat.roll_mode = 0
		_refresh_ui_state()
	)
	_drum_pad_box.add_child(_roll_8_btn)

	_roll_16_btn = Button.new()
	_roll_16_btn.text = "1/16"
	_roll_16_btn.tooltip_text = "Hold: Synced 1/16 Glitch Roll"
	_roll_16_btn.focus_mode = Control.FOCUS_NONE
	_roll_16_btn.button_down.connect(func() -> void:
		_beat.ensure_audio_started()
		_beat.roll_mode = 2
		_refresh_ui_state()
	)
	_roll_16_btn.button_up.connect(func() -> void:
		if _beat.roll_mode == 2:
			_beat.roll_mode = 0
		_refresh_ui_state()
	)
	_drum_pad_box.add_child(_roll_16_btn)

	_roll_32_btn = Button.new()
	_roll_32_btn.text = "1/32"
	_roll_32_btn.tooltip_text = "Hold: Synced 1/32 Hyper Stutter Roll"
	_roll_32_btn.focus_mode = Control.FOCUS_NONE
	_roll_32_btn.button_down.connect(func() -> void:
		_beat.ensure_audio_started()
		_beat.roll_mode = 3
		_refresh_ui_state()
	)
	_roll_32_btn.button_up.connect(func() -> void:
		if _beat.roll_mode == 3:
			_beat.roll_mode = 0
		_refresh_ui_state()
	)
	_drum_pad_box.add_child(_roll_32_btn)

	# Beat Sliders (BPM, Swing, Humanize, Kit Pitch, Kit Decay, Volume)
	_add_slider_control(_beat_sliders_box, "bpm", "BPM", 60.0, 180.0, 1.0, _beat.bpm, func(v: float) -> void:
		_beat.set_bpm(v)
		_set_slider_text("bpm", "%d" % int(round(v)))
		_top_bpm_label.text = "%d BPM" % int(round(v))
	)
	_add_slider_control(_beat_sliders_box, "swing", "SWING", 0.0, 0.35, 0.01, _beat.swing, func(v: float) -> void:
		_beat.swing = v
		_set_slider_text("swing", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_beat_sliders_box, "human", "HUMAN", 0.0, 1.0, 0.02, _beat.humanize, func(v: float) -> void:
		_beat.humanize = v
		_set_slider_text("human", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_beat_sliders_box, "kpitch", "PITCH", -6.0, 6.0, 0.5, _beat.kit_pitch, func(v: float) -> void:
		_beat.kit_pitch = v
		_set_slider_text("kpitch", "%+.1fst" % v)
	)
	_add_slider_control(_beat_sliders_box, "kdecay", "DECAY", 0.5, 1.8, 0.05, _beat.kit_decay, func(v: float) -> void:
		_beat.kit_decay = v
		_set_slider_text("kdecay", "%d%%" % int(round(v * 100.0)))
	)
	_add_slider_control(_beat_sliders_box, "bvol", "VOL", 0.0, 1.0, 0.01, _beat.master_volume, func(v: float) -> void:
		_beat.master_volume = v
		_set_slider_text("bvol", "%d%%" % int(round(v * 100.0)))
	)

	# Programmable Launch Pads quantize selector & Pad Editor dropdowns
	_edit_pad_badge.add_theme_font_override("font", _font_mono)
	_edit_pad_badge.add_theme_font_size_override("font_size", 11)
	_edit_pad_badge.add_theme_color_override("font_color", Color(1.0, 0.78, 0.24))

	for i in range(LaunchPadEngine.QUANTIZE_NAMES.size()):
		var qbtn := Button.new()
		qbtn.text = LaunchPadEngine.QUANTIZE_NAMES[i]
		qbtn.focus_mode = Control.FOCUS_NONE
		var q_idx := i
		qbtn.pressed.connect(func() -> void:
			_play_click()
			_launch_engine.quantize_mode = q_idx
			_refresh_ui_state()
		)
		_launch_quant_box.add_child(qbtn)
		_launch_quant_buttons.append(qbtn)

	_edit_root_option.clear()
	for i in range(LaunchPadEngine.NOTE_NAMES.size()):
		_edit_root_option.add_item(LaunchPadEngine.NOTE_NAMES[i], i)

	_edit_quality_option.clear()
	for i in range(LaunchPadEngine.CHORD_QUALITIES.size()):
		_edit_quality_option.add_item(str(LaunchPadEngine.CHORD_QUALITIES[i].get("name", "")), i)

	_edit_prog_option.clear()
	for i in range(LaunchPadEngine.PROG_PRESETS.size()):
		_edit_prog_option.add_item(str(LaunchPadEngine.PROG_PRESETS[i].get("name", "")), i)

	_edit_loop_option.clear()
	for i in range(LaunchPadEngine.LOOP_PRESETS.size()):
		_edit_loop_option.add_item(str(LaunchPadEngine.LOOP_PRESETS[i].get("name", "")), i)


func _set_slider_val(key: String, value: float, text_str: String) -> void:
	if not _sliders.has(key):
		return
	var entry: Dictionary = _sliders[key]
	(entry["slider"] as HSlider).set_value_no_signal(value)
	(entry["val"] as Label).text = text_str


func _set_slider_text(key: String, text_str: String) -> void:
	if not _sliders.has(key):
		return
	var entry: Dictionary = _sliders[key]
	(entry["val"] as Label).text = text_str


func _wire_signals() -> void:
	_playfield.first_interaction.connect(func() -> void:
		_hint_fading = true
		_synth.ensure_audio_started()
		_beat.ensure_audio_started()
		if _gyro.enabled:
			_gyro.request_web_permission()
	)

	_beat_playfield.first_interaction.connect(func() -> void:
		_hint_fading = true
		_synth.ensure_audio_started()
		_beat.ensure_audio_started()
	)

	_xy_playfield.first_interaction.connect(func() -> void:
		_hint_fading = true
		_synth.ensure_audio_started()
		_beat.ensure_audio_started()
		if _gyro.enabled:
			_gyro.request_web_permission()
	)

	_seq_playfield.first_interaction.connect(func() -> void:
		_hint_fading = true
		_synth.ensure_audio_started()
		_beat.ensure_audio_started()
	)

	_x_axis_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var pid := _x_axis_option.get_item_id(idx)
		_xy_playfield.set_axes(pid, _xy_playfield.y_param)
		_refresh_ui_state()
	)

	_y_axis_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var pid := _y_axis_option.get_item_id(idx)
		_xy_playfield.set_axes(_xy_playfield.x_param, pid)
		_refresh_ui_state()
	)

	_swap_axes_btn.pressed.connect(func() -> void:
		_play_click()
		_xy_playfield.set_axes(_xy_playfield.y_param, _xy_playfield.x_param)
		_refresh_ui_state()
	)

	_xy_latch_btn.pressed.connect(func() -> void:
		_play_click()
		_xy_playfield.set_latch_enabled(not _xy_playfield.latch_enabled)
		_refresh_ui_state()
	)

	_xy_clear_btn.pressed.connect(func() -> void:
		_play_click()
		_xy_playfield.clear_all_pucks()
		_refresh_ui_state()
	)

	_xy_mode_axes_btn.pressed.connect(func() -> void:
		_play_click()
		_set_xy_submode(XyPerformancePad.PadMode.AXES)
	)

	_xy_mode_morph_btn.pressed.connect(func() -> void:
		_play_click()
		_set_xy_submode(XyPerformancePad.PadMode.PRESET_MORPH)
	)

	_morph_a_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		_morph_a_idx = clampi(idx, 0, maxi(_all_bank_presets.size() - 1, 0))
		_sync_preset_morph_pair()
		_refresh_ui_state()
	)

	_morph_b_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		_morph_b_idx = clampi(idx, 0, maxi(_all_bank_presets.size() - 1, 0))
		_sync_preset_morph_pair()
		_refresh_ui_state()
	)

	_morph_swap_btn.pressed.connect(func() -> void:
		_play_click()
		var tmp := _morph_a_idx
		_morph_a_idx = _morph_b_idx
		_morph_b_idx = tmp
		_sync_preset_morph_pair()
		_refresh_ui_state()
	)

	_morph_y_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var tid := _morph_y_option.get_item_id(idx)
		_xy_playfield.set_morph_y_target(tid)
		_refresh_ui_state()
	)

	_morph_audition_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.set_morph_audition(not _synth.is_morph_audition_active())
		_refresh_ui_state()
	)

	_beat.playing_changed.connect(func(_is_playing: bool) -> void:
		_refresh_ui_state()
	)
	_beat.kick_triggered.connect(_synth.trigger_sidechain_pulse)
	_beat.drum_triggered.connect(_step_seq.capture_drum_hit)
	_beat.drum_triggered.connect(_midi_rec.record_drum_hit)

	# Main Tab Switcher (SYNTH | BEAT PAD | SEQ LOOP) — never interrupts beat, sequencer, or synth drones!
	_synth_tab_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_tab(ActiveTab.SYNTH)
	)
	_beat_tab_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_tab(ActiveTab.BEAT_PAD)
	)
	_seq_tab_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_tab(ActiveTab.SEQ_LOOP)
	)

	# Synth Sub-Rack Tabs
	_sub_main_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_synth_sub_tab(SynthSubTab.MAIN)
	)
	_sub_osc_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_synth_sub_tab(SynthSubTab.OSC)
	)
	_sub_lfo_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_synth_sub_tab(SynthSubTab.LFO)
	)
	_sub_arp_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_synth_sub_tab(SynthSubTab.ARP)
	)
	_sub_fx_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_synth_sub_tab(SynthSubTab.FX)
	)

	# Dual-LFO Modulation Matrix toggles & Tempo-Sync switches
	_lfo1_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.lfo1_enabled = not _synth.lfo1_enabled
		_refresh_ui_state()
	)
	_lfo1_sync_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.lfo1_sync = not _synth.lfo1_sync
		_refresh_ui_state()
	)
	_lfo2_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.lfo2_enabled = not _synth.lfo2_enabled
		_refresh_ui_state()
	)
	_lfo2_sync_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.lfo2_sync = not _synth.lfo2_sync
		_refresh_ui_state()
	)

	# Curated Preset Sound Bank selector, quick-step arrows & pop-up browser
	_bank_preset_option.item_selected.connect(func(idx: int) -> void:
		_apply_sound_bank_by_index(idx, true)
	)
	_bank_prev_btn.pressed.connect(func() -> void:
		var count := maxi(_all_bank_presets.size(), 1)
		var base := _active_bank_idx if _active_bank_idx >= 0 else 0
		var prev_idx := posmod(base - 1, count)
		_apply_sound_bank_by_index(prev_idx, true)
	)
	_bank_next_btn.pressed.connect(func() -> void:
		var count := maxi(_all_bank_presets.size(), 1)
		var next_idx := 0 if _active_bank_idx < 0 else posmod(_active_bank_idx + 1, count)
		_apply_sound_bank_by_index(next_idx, true)
	)
	_bank_browse_btn.pressed.connect(func() -> void:
		_play_click()
		if _preset_browser != null:
			_preset_browser.open_modal(_all_bank_presets, _active_bank_idx, _accent_color, _favorite_ids)
			_refresh_ui_state()
	)

	# Custom Glowing Color Palette Theme selector & quick-step arrows
	_palette_option.item_selected.connect(func(idx: int) -> void:
		_apply_color_palette(idx, true)
	)
	_palette_prev_btn.pressed.connect(func() -> void:
		var count := SynthPresets.COLOR_PALETTES.size()
		var prev_idx := posmod(_active_palette_idx - 1, count)
		_apply_color_palette(prev_idx, true)
	)
	_palette_next_btn.pressed.connect(func() -> void:
		var count := SynthPresets.COLOR_PALETTES.size()
		var next_idx := posmod(_active_palette_idx + 1, count)
		_apply_color_palette(next_idx, true)
	)

	# Interactive Background Particle Swarm mode toggle
	_swarm_btn.pressed.connect(func() -> void:
		_play_click()
		var next_mode := (_particle_swarm.swarm_mode + 1) % ParticleSwarmVisualizer.MODE_NAMES.size()
		_particle_swarm.set_swarm_mode(next_mode)
		_refresh_ui_state()
	)

	# Generative Particle Visualizer mode toggle (Nebula Swirl / Vortex Pulse / Starburst / Off)
	_gen_particles_btn.pressed.connect(func() -> void:
		_play_click()
		var next_gen := (_gen_particles.gen_mode + 1) % GenerativeParticleVisualizer.MODE_NAMES.size()
		_gen_particles.set_gen_mode(next_gen)
		_refresh_ui_state()
	)

	# Background Visualizer Display Mode toggle (Spectrum / Live Oscilloscope / Dual)
	_viz_mode_btn.pressed.connect(func() -> void:
		_play_click()
		var next_viz := (_spectrum_viz.viz_mode + 1) % SpectrumVisualizer.VIZ_MODE_NAMES.size()
		_spectrum_viz.set_viz_mode(next_viz)
		_refresh_ui_state()
	)

	# Programmable Arpeggiator Rhythm Grid & Length / Preset controls
	_arp_len_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.set_arp_rhythm_length(16 if _synth.arp_rhythm_length < 16 else 8)
		_refresh_ui_state()
	)
	_arp_rhythm_preset_btn.pressed.connect(func() -> void:
		_play_click()
		var cnt := SynthPresets.ARP_RHYTHM_PRESETS.size()
		var nxt := 0 if _synth.arp_rhythm_preset < 0 else ((_synth.arp_rhythm_preset + 1) % cnt)
		_synth.apply_arp_rhythm_preset(nxt)
		_synth.arp_enabled = true
		_refresh_ui_state()
	)
	_arp_rhythm_grid.step_changed.connect(func(step_idx: int, new_state: int) -> void:
		_play_click()
		_synth.set_arp_rhythm_step(step_idx, new_state)
		_synth.arp_enabled = true
		_refresh_ui_state()
	)

	# Gyroscope Tilt FX Warp toggle (Delay Feedback + Bitcrush Distortion)
	_gyro_warp_btn.pressed.connect(func() -> void:
		_play_click()
		_gyro_fx_warp = not _gyro_fx_warp
		if _gyro_fx_warp and not _gyro.enabled:
			_gyro.enabled = true
			_gyro.request_web_permission()
			_gyro.recenter()
		_refresh_ui_state()
	)

	# Generative Emotional Tone / Mood Prompt Bar
	_mood_input.set_meta(&"text_entry_title", "MOOD")
	_mood_input.set_meta(&"text_entry_action", "MORPH")
	_mood_input.text_submitted.connect(func(txt: String) -> void:
		_mood_input.release_focus()
		_trigger_mood_morph(txt)
	)
	_mood_apply_btn.pressed.connect(func() -> void:
		_mood_input.release_focus()
		_trigger_mood_morph(_mood_input.text)
	)

	# Performance Macros (momentary hold!)
	_riser_btn.button_down.connect(func() -> void:
		_synth.macro_riser = true
		_refresh_ui_state()
	)
	_riser_btn.button_up.connect(func() -> void:
		_synth.macro_riser = false
		_refresh_ui_state()
	)
	_drop_btn.button_down.connect(func() -> void:
		_synth.macro_drop = true
		_beat.trigger_drum("kick", 1.1)
		_refresh_ui_state()
	)
	_drop_btn.button_up.connect(func() -> void:
		_synth.macro_drop = false
		_refresh_ui_state()
	)
	_space_btn.button_down.connect(func() -> void:
		_synth.macro_space = true
		_refresh_ui_state()
	)
	_space_btn.button_up.connect(func() -> void:
		_synth.macro_space = false
		_refresh_ui_state()
	)

	# Synced Loop Recorder controls
	_loop_rec_btn.pressed.connect(func() -> void:
		_play_click()
		_looper.toggle_record()
		_refresh_ui_state()
	)
	_loop_play_btn.pressed.connect(func() -> void:
		_play_click()
		_looper.toggle_play()
		_refresh_ui_state()
	)
	_loop_len_btn.pressed.connect(func() -> void:
		_play_click()
		var bars := _looper.toggle_bar_length()
		_loop_len_btn.text = "%dB" % bars
	)
	_loop_clr_btn.pressed.connect(func() -> void:
		_play_click()
		_looper.clear_loop()
		_refresh_ui_state()
	)

	# Top Bar BPM Quick Controls (Beat Pad tab)
	_top_bpm_down_btn.pressed.connect(func() -> void:
		_play_click()
		_beat.set_bpm(_beat.bpm - 2.0)
		_refresh_ui_state()
	)
	_top_bpm_up_btn.pressed.connect(func() -> void:
		_play_click()
		_beat.set_bpm(_beat.bpm + 2.0)
		_refresh_ui_state()
	)
	_top_tap_btn.pressed.connect(func() -> void:
		_play_click()
		_beat.register_tap_tempo()
		_refresh_ui_state()
	)

	# Global Toggles
	_harp_btn.pressed.connect(func() -> void:
		_play_click()
		var next_harp := not _playfield.harp_mode
		if next_harp and _xy_pad_mode:
			_set_xy_pad_mode(false)
		if next_harp and _air_theremin.enabled:
			_air_theremin.set_enabled(false)
		_playfield.set_harp_mode(next_harp)
		if next_harp and _active_tab != ActiveTab.SYNTH:
			_switch_tab(ActiveTab.SYNTH)
		else:
			_update_hint_text(true)
			_refresh_ui_state()
	)

	_theremin_btn.pressed.connect(func() -> void:
		_play_click()
		var next_theremin := not _playfield.theremin_mode
		if next_theremin and _xy_pad_mode:
			_set_xy_pad_mode(false)
		if not next_theremin and _air_theremin.enabled:
			_air_theremin.set_enabled(false)
		_playfield.set_theremin_mode(next_theremin)
		if next_theremin and _active_tab != ActiveTab.SYNTH:
			_switch_tab(ActiveTab.SYNTH)
		else:
			_update_hint_text(true)
			_refresh_ui_state()
	)

	_air_cam_btn.pressed.connect(func() -> void:
		_play_click()
		if not _playfield.theremin_mode:
			if _xy_pad_mode:
				_set_xy_pad_mode(false)
			_playfield.set_theremin_mode(true)
			if _active_tab != ActiveTab.SYNTH:
				_switch_tab(ActiveTab.SYNTH)
		_air_theremin.set_enabled(not _air_theremin.enabled)
		_update_hint_text(true)
		_refresh_ui_state()
	)

	_xy_pad_btn.pressed.connect(func() -> void:
		_play_click()
		var next_xy := not _xy_pad_mode
		_set_xy_pad_mode(next_xy)
		if next_xy and _active_tab != ActiveTab.SYNTH:
			_switch_tab(ActiveTab.SYNTH)
		else:
			_update_hint_text(true)
			_refresh_ui_state()
	)

	var toggle_beat := func() -> void:
		_play_click()
		_beat.set_playing(not _beat.playing)
		_refresh_ui_state()

	_beat_btn.pressed.connect(toggle_beat)
	_beat_play_btn.pressed.connect(toggle_beat)

	_beat_fill_btn.button_down.connect(func() -> void:
		_beat.ensure_audio_started()
		if not _beat.playing:
			_beat.set_playing(true)
		_beat.fill_active = true
		_refresh_ui_state()
	)
	_beat_fill_btn.button_up.connect(func() -> void:
		_beat.fill_active = false
		_refresh_ui_state()
	)

	_arp_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.arp_enabled = not _synth.arp_enabled
		if not _synth.arp_enabled:
			_synth.clear_arp_latch_voices()
		_refresh_ui_state()
	)

	_space_preset_btn.pressed.connect(func() -> void:
		_play_click()
		var next_idx := (_synth.reverb_preset + 1) % SynthPresets.REVERB_PRESETS.size()
		_synth.set_reverb_preset(next_idx, false)
		_refresh_ui_state()
	)

	_echo_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.echo_enabled = not _synth.echo_enabled
		_refresh_ui_state()
	)

	_drone_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.set_drone_hold(not _synth.drone_hold)
		_refresh_ui_state()
	)

	_clear_drone_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.clear_drone_voices()
		_refresh_ui_state()
	)

	_hover_btn.pressed.connect(func() -> void:
		_play_click()
		_playfield.hover_play_enabled = not _playfield.hover_play_enabled
		if not _playfield.hover_play_enabled:
			_synth.release_voice("mouse")
		_refresh_ui_state()
	)

	_gyro_btn.pressed.connect(func() -> void:
		_play_click()
		_gyro.enabled = not _gyro.enabled
		if _gyro.enabled:
			_gyro.request_web_permission()
			_gyro.recenter()
		_refresh_ui_state()
	)

	_zero_btn.pressed.connect(func() -> void:
		_play_click()
		if _gyro.enabled:
			_gyro.request_web_permission()
		_gyro.recenter()
		_xy_playfield.clear_all_pucks()
	)

	_mic_btn.pressed.connect(func() -> void:
		_play_click()
		var next_on := not _mic.enabled
		_mic_target_bpm = 0.0
		_mic_lock_announced = false
		_mic.set_enabled(next_on)
		if _mic.enabled:
			_show_status_toast("● MIC LISTENING  ·  PLAY MUSIC OR SOUND TO SYNC KEY & BPM", 2.8, Color(0.18, 1.0, 0.78, 0.96))
		else:
			if _mic.status == MicAudioAnalyzer.Status.OFF:
				_show_status_toast("MIC SYNC OFF", 1.5, Color(0.75, 0.88, 1.0, 0.85))
		_refresh_ui_state()
	)

	_mic.state_changed.connect(func() -> void:
		if not _mic.enabled:
			_mic_target_bpm = 0.0
		_refresh_ui_state()
	)

	_mic.permission_failed.connect(func(reason: String) -> void:
		_mic_target_bpm = 0.0
		_show_status_toast(reason, 3.4, Color(1.0, 0.62, 0.28, 0.98))
		_refresh_ui_state()
	)

	_mic.bpm_locked.connect(func(new_bpm: float, _conf: float) -> void:
		if _mic.auto_track:
			_mic_target_bpm = clampf(new_bpm, 60.0, 180.0)
			if not _mic_lock_announced:
				_mic_lock_announced = true
				_show_status_toast("● MIC CALIBRATED  ·  %s" % _mic.get_lock_badge_text(), 2.6, Color(0.18, 1.0, 0.78, 0.96))
	)

	_mic.key_locked.connect(func(root_semi: int, scale_m: int, _conf: float) -> void:
		if not _mic.auto_track:
			return
		var changed := (_synth.root_semitone != root_semi) or (_synth.scale_mode != scale_m)
		_synth.root_semitone = posmod(root_semi, 12)
		_synth.scale_mode = clampi(scale_m, 0, SynthPresets.SCALE_NAMES.size() - 1)
		_synth.refresh_voice_pitches()
		if changed or not _mic_lock_announced:
			_mic_lock_announced = true
			_show_status_toast("● MIC CALIBRATED  ·  %s" % _mic.get_lock_badge_text(), 2.6, Color(0.18, 1.0, 0.78, 0.96))
		_refresh_ui_state()
	)

	_ai_bridge_btn.pressed.connect(func() -> void:
		_play_click()
		if _llm_modal != null:
			_llm_modal.open_modal(_accent_color)
	)

	_launch_sync_mem_btn.pressed.connect(func() -> void:
		_play_click()
		_launch_engine.sync_from_chord_memory(_chord_mem)
		_show_status_toast("● SYNCED TOP 8 LAUNCH PADS FROM CHORD MEMORY (%s)" % ChordMemoryEngine.BANK_NAMES[_chord_mem.bank_index], 2.2, Color(0.18, 1.0, 0.78))
		_refresh_ui_state()
	)

	_chord_mem.state_changed.connect(func() -> void:
		_refresh_ui_state()
	)

	_chord_mem.slot_captured.connect(func(slot_i: int, lbl: String) -> void:
		_show_status_toast("● CAPTURED CHORD SLOT %d: %s" % [slot_i + 1, lbl], 2.2, Color(0.18, 1.0, 0.78))
		_refresh_ui_state()
	)

	_gyro_radar.recenter_requested.connect(func() -> void:
		_play_click()
		if _gyro.enabled:
			_gyro.request_web_permission()
		_gyro.recenter()
	)

	_oct_down_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.octave = clampi(_synth.octave - 1, -2, 2)
		_synth.refresh_voice_pitches()
		_refresh_ui_state()
	)

	_oct_up_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.octave = clampi(_synth.octave + 1, -2, 2)
		_synth.refresh_voice_pitches()
		_refresh_ui_state()
	)

	_rack_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_rack_expanded = not _rack_expanded
		_row2_stack.visible = _rack_expanded
		_rack_toggle_btn.text = "FX -" if _rack_expanded else "FX +"
		_update_playfield_offsets()
	)

	_vinyl_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.vinyl_enabled = not _synth.vinyl_enabled
		if _synth.vinyl_enabled and _synth.vinyl_warmth < 0.01 and _synth.vinyl_crackle < 0.01:
			_synth.vinyl_warmth = 0.55
			_synth.vinyl_crackle = 0.28
		_refresh_ui_state()
	)

	_sidechain_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.sidechain_enabled = not _synth.sidechain_enabled
		if _synth.sidechain_enabled and _synth.sidechain_depth < 0.05:
			_synth.sidechain_depth = 0.68
		_refresh_ui_state()
	)

	_midi_rec_btn.pressed.connect(_handle_midi_rec_toggle)
	_midi_export_btn.pressed.connect(_handle_midi_export)
	_stem_export_btn.pressed.connect(func() -> void:
		_open_stem_modal("live")
	)

	_midi_rec.state_changed.connect(func() -> void:
		_refresh_ui_state()
	)
	_stem_exporter.state_changed.connect(func() -> void:
		_refresh_ui_state()
	)

	_beat_rack_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_beat_rack_expanded = not _beat_rack_expanded
		_beat_row2.visible = _beat_rack_expanded
		_beat_rack_toggle_btn.text = "PADS -" if _beat_rack_expanded else "PADS +"
		_update_playfield_offsets()
	)

	# UI Size Toggle (1x Default / 1.25x Medium / 1.5x Large)
	_ui_size_btn.pressed.connect(func() -> void:
		_play_click()
		_apply_ui_size_tier((_ui_size_tier + 1) % UI_SIZE_SCALES.size(), true)
	)

	# Master Spatial 3D Panner & Stereo Width controls
	_spatial_pad.manual_drag_started.connect(func() -> void:
		if _spatial_auto_pan:
			_spatial_auto_pan = false
			_refresh_ui_state()
		_show_focus_for_spatial()
	)
	_spatial_pad.position_changed.connect(func(sx: float, sz: float) -> void:
		_spatial_x = sx
		_spatial_z = sz
		_sync_master_spatial()
		if _focus_active_spatial:
			_update_focus_for_spatial()
	)
	_spatial_pad.manual_drag_ended.connect(func() -> void:
		if _focus_active_spatial:
			_hide_focus_overlay()
	)
	_spatial_auto_btn.pressed.connect(func() -> void:
		_play_click()
		_spatial_auto_pan = not _spatial_auto_pan
		_refresh_ui_state()
	)
	_spatial_center_btn.pressed.connect(func() -> void:
		_play_click()
		_spatial_auto_pan = false
		_spatial_x = 0.0
		_spatial_z = 0.0
		_stereo_width = 1.0
		_spatial_preset_idx = 0
		_sync_master_spatial()
		_refresh_ui_state()
	)
	_spatial_preset_btn.pressed.connect(func() -> void:
		_play_click()
		_spatial_preset_idx = (_spatial_preset_idx + 1) % SynthPresets.SPATIAL_PRESETS.size()
		var sp: Dictionary = SynthPresets.SPATIAL_PRESETS[_spatial_preset_idx]
		_spatial_x = float(sp["x"])
		_spatial_z = float(sp["z"])
		_stereo_width = float(sp["width"])
		_spatial_auto_pan = bool(sp["auto"])
		_sync_master_spatial()
		_refresh_ui_state()
	)
	_sc_preset_btn.pressed.connect(func() -> void:
		_play_click()
		_sc_preset_idx = (_sc_preset_idx + 1) % SynthPresets.SIDECHAIN_PRESETS.size()
		var sc: Dictionary = SynthPresets.SIDECHAIN_PRESETS[_sc_preset_idx]
		_synth.sidechain_enabled = bool(sc["enabled"])
		_synth.sidechain_depth = float(sc["depth"])
		_synth.sidechain_release = float(sc["release"])
		_refresh_ui_state()
	)

	# Module Presets & Explicit OFF / BYPASS Presets
	_osc_preset_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var p: Dictionary = SynthPresets.OSC_FLT_PRESETS[clampi(idx, 0, SynthPresets.OSC_FLT_PRESETS.size() - 1)]
		_synth.filter_mode = int(p["filter_mode"])
		_synth.filter_cutoff = float(p["cutoff"])
		_synth.filter_res = float(p["res"])
		_synth.filter_env_amt = float(p["fenv"])
		_synth.sub_level = float(p["sub"])
		_synth.detune = float(p["detune"])
		_synth.glide_amount = float(p["glide"])
		_synth.env_attack = float(p["attack"])
		_synth.env_release = float(p["release"])
		_refresh_ui_state()
	)

	_lfo_preset_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		_apply_lfo_preset(idx)
	)
	_lfo_off_btn.pressed.connect(func() -> void:
		_play_click()
		_apply_lfo_preset(0)
	)

	_arp_preset_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var p: Dictionary = SynthPresets.ARP_MODULE_PRESETS[clampi(idx, 0, SynthPresets.ARP_MODULE_PRESETS.size() - 1)]
		_synth.arp_enabled = bool(p["arp_on"])
		if not _synth.arp_enabled:
			_synth.clear_arp_latch_voices()
		_synth.arp_mode = int(p["mode"])
		_synth.arp_rate = int(p["rate"])
		_synth.arp_octaves = int(p["oct"])
		_synth.apply_arp_rhythm_preset(int(p["rhythm"]))
		if p.has("swing"):
			_synth.arp_swing = clampf(float(p["swing"]), 0.0, 0.35)
		if p.has("gate"):
			_synth.arp_gate_length = clampf(float(p["gate"]), 0.15, 0.98)
		_synth.chord_mode = int(p["chord"])
		_synth.set_chord_progression(int(p["prog"]))
		_synth.set_smart_chord_enabled(bool(p["smart"]))
		_refresh_ui_state()
	)

	_vinyl_preset_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var p: Dictionary = SynthPresets.VINYL_PRESETS[clampi(idx, 0, SynthPresets.VINYL_PRESETS.size() - 1)]
		_synth.vinyl_enabled = bool(p["enabled"])
		_synth.vinyl_warmth = float(p["warmth"])
		_synth.vinyl_crackle = float(p["crackle"])
		_refresh_ui_state()
	)

	_delay_preset_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var p: Dictionary = SynthPresets.DELAY_PRESETS[clampi(idx, 0, SynthPresets.DELAY_PRESETS.size() - 1)]
		_synth.echo_enabled = bool(p["enabled"])
		_synth.delay_sync_mode = int(p["sync"])
		_synth.delay_ping_pong = bool(p["pp"])
		_synth.echo_mix = float(p["mix"])
		_synth.echo_feedback = float(p["fdbk"])
		_synth.delay_damping = float(p["damp"])
		_synth.echo_time = float(p["time"])
		_refresh_ui_state()
	)

	_fx_off_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.overdrive = 0.0
		_synth.bitcrush = 0.0
		_synth.vinyl_enabled = false
		_synth.vinyl_warmth = 0.0
		_synth.vinyl_crackle = 0.0
		_synth.chorus_mix = 0.0
		_synth.reverb_enabled = false
		_synth.reverb_mix = 0.0
		_synth.set_reverb_preset(SynthPresets.ReverbPreset.OFF, false)
		_synth.echo_enabled = false
		_synth.echo_mix = 0.0
		_synth.lfo_depth = 0.0
		_synth.res_sweep_enabled = false
		_synth.sidechain_enabled = false
		_spatial_auto_pan = false
		_spatial_x = 0.0
		_spatial_z = 0.0
		_stereo_width = 1.0
		_sc_preset_idx = 0
		_spatial_preset_idx = 0
		_vinyl_preset_option.select(0)
		_delay_preset_option.select(0)
		_res_sweep_preset_option.select(0)
		_sync_master_spatial()
		_refresh_ui_state()
	)

	_res_sweep_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.res_sweep_enabled = not _synth.res_sweep_enabled
		if _synth.res_sweep_enabled and _synth.res_sweep_depth < 0.05:
			_synth.res_sweep_depth = 0.62
		_refresh_ui_state()
	)

	_res_sweep_preset_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var p: Dictionary = SynthPresets.RES_SWEEP_PRESETS[clampi(idx, 0, SynthPresets.RES_SWEEP_PRESETS.size() - 1)]
		_synth.res_sweep_enabled = bool(p["enabled"])
		_synth.res_sweep_rate = float(p["rate"])
		_synth.res_sweep_depth = float(p["depth"])
		_refresh_ui_state()
	)

	_bus_comp_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_master_comp_enabled = not _master_comp_enabled
		_sync_master_compressor()
		_refresh_ui_state()
	)

	_bus_comp_preset_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var p: Dictionary = SynthPresets.BUS_COMP_PRESETS[clampi(idx, 0, SynthPresets.BUS_COMP_PRESETS.size() - 1)]
		_master_comp_enabled = bool(p["enabled"])
		_master_comp_threshold_db = float(p["thresh_db"])
		_master_comp_ratio = float(p["ratio"])
		_master_comp_attack_ms = float(p["attack_ms"])
		_master_comp_release_ms = float(p["release_ms"])
		_master_comp_makeup_db = float(p["makeup_db"])
		_sync_master_compressor()
		_refresh_ui_state()
	)

	_limiter_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_master_limiter_enabled = not _master_limiter_enabled
		_sync_master_output()
		_refresh_ui_state()
	)

	_master_preset_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		var p: Dictionary = SynthPresets.MASTER_OUT_PRESETS[clampi(idx, 0, SynthPresets.MASTER_OUT_PRESETS.size() - 1)]
		_master_limiter_enabled = bool(p["limiter"])
		_master_tube_drive = float(p["tube"])
		_master_input_gain_db = float(p["gain_db"])
		_master_ceiling_db = float(p["ceil_db"])
		_sync_master_output()
		_refresh_ui_state()
	)

	_beat_kit_option.item_selected.connect(func(idx: int) -> void:
		_play_click()
		_beat.apply_kit(idx)
		_refresh_ui_state()
	)

	# Master Tempo-Synced Stereo Delay toggles
	_delay_toggle_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.echo_enabled = not _synth.echo_enabled
		_refresh_ui_state()
	)
	_delay_ping_pong_btn.pressed.connect(func() -> void:
		_play_click()
		_synth.delay_ping_pong = not _synth.delay_ping_pong
		_refresh_ui_state()
	)

	# Visual Step Sequencer Loop Recorder controls
	_seq_play_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.toggle_play()
		_refresh_ui_state()
	)
	_seq_rec_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.toggle_record()
		_refresh_ui_state()
	)
	_seq_len_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.cycle_bar_length()
		_seq_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_seq_synth_mute_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.synth_muted = not _step_seq.synth_muted
		_seq_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_seq_beat_mute_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.beat_muted = not _step_seq.beat_muted
		_seq_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_seq_seed_btn.pressed.connect(func() -> void:
		_play_preset_chime()
		_step_seq.seed_starter_groove()
		_seq_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_seq_export_midi_btn.pressed.connect(func() -> void:
		var res := _midi_rec.export_step_sequencer(_step_seq)
		if bool(res.get("ok", false)):
			_play_preset_chime()
			_seq_export_flash_text = "EXPORTED .MID"
			_seq_export_flash_timer = 2.0
			_seq_export_midi_btn.tooltip_text = "Exported %s (%dB · %d melody, %d drums)" % [
				str(res.get("filename", "")),
				int(res.get("bars", _step_seq.bar_count)),
				int(res.get("notes", 0)),
				int(res.get("drums", 0)),
			]
		else:
			_play_click()
			_seq_export_flash_text = str(res.get("message", "NO STEPS"))
			_seq_export_flash_timer = 1.4
		_refresh_ui_state()
	)
	_seq_export_stems_btn.pressed.connect(func() -> void:
		_open_stem_modal("seq")
	)
	_seq_undo_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.undo()
		_seq_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_seq_clr_synth_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.clear_synth()
		_seq_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_seq_clr_beat_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.clear_beat()
		_seq_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_seq_clr_all_btn.pressed.connect(func() -> void:
		_play_click()
		_step_seq.clear_all()
		_seq_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_step_seq.state_changed.connect(func() -> void:
		_refresh_ui_state()
	)
	_step_seq.pattern_modified.connect(func() -> void:
		_refresh_ui_state()
	)

	# Programmable Launch Pads tab, engine & Pad Editor signals
	_launch_tab_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_tab(ActiveTab.LAUNCH_PADS)
	)
	_launch_playfield.first_interaction.connect(func() -> void:
		_hint_fading = true
		_synth.ensure_audio_started()
		_beat.ensure_audio_started()
	)
	_launch_playfield.pad_selected_for_edit.connect(func(_pad_idx: int) -> void:
		_play_click()
		_sync_launch_editor_ui()
		_refresh_ui_state()
	)
	_launch_engine.state_changed.connect(func() -> void:
		_launch_playfield.queue_redraw()
		_refresh_ui_state()
	)
	_launch_engine.pad_triggered.connect(func(pad_idx: int, col: Color) -> void:
		if _launch_playfield.visible:
			_launch_playfield.spawn_pad_ripple(pad_idx, col)
	)

	_launch_solo_btn.pressed.connect(func() -> void:
		_play_click()
		_launch_engine.chord_solo_mode = not _launch_engine.chord_solo_mode
		_refresh_ui_state()
	)
	_launch_edit_btn.pressed.connect(func() -> void:
		_play_click()
		var next_edit := not _launch_playfield.edit_mode
		_launch_playfield.set_edit_mode(next_edit)
		_launch_edit_row.visible = next_edit
		if next_edit:
			_sync_launch_editor_ui()
		_update_playfield_offsets()
		_refresh_ui_state()
	)
	_launch_stop_all_btn.pressed.connect(func() -> void:
		_play_click()
		_launch_engine.stop_all()
		_refresh_ui_state()
	)
	_launch_reset_btn.pressed.connect(func() -> void:
		_play_preset_chime()
		_launch_engine.reset_default_pads()
		_sync_launch_editor_ui()
		_refresh_ui_state()
	)

	# Pad Editor controls
	_edit_role_btn.pressed.connect(func() -> void:
		_play_click()
		var idx := _launch_playfield.selected_pad_idx
		var cur_role := int(_launch_engine.get_pad(idx).get("role", LaunchPadEngine.PadRole.CHORD))
		var next_role := LaunchPadEngine.PadRole.LOOP if cur_role == LaunchPadEngine.PadRole.CHORD else LaunchPadEngine.PadRole.CHORD
		_launch_engine.set_pad_field(idx, "role", next_role)
		_sync_launch_editor_ui()
	)
	_edit_chord_mode_btn.pressed.connect(func() -> void:
		_play_click()
		var idx := _launch_playfield.selected_pad_idx
		var cur_cm := int(_launch_engine.get_pad(idx).get("chord_mode", LaunchPadEngine.ChordPlayMode.SINGLE))
		var next_cm := LaunchPadEngine.ChordPlayMode.PROGRESSION if cur_cm == LaunchPadEngine.ChordPlayMode.SINGLE else LaunchPadEngine.ChordPlayMode.SINGLE
		_launch_engine.set_pad_field(idx, "chord_mode", next_cm)
		_sync_launch_editor_ui()
	)
	_edit_root_option.item_selected.connect(func(item_idx: int) -> void:
		_play_click()
		var idx := _launch_playfield.selected_pad_idx
		_launch_engine.set_pad_field(idx, "root", _edit_root_option.get_item_id(item_idx))
		_sync_launch_editor_ui()
	)
	_edit_quality_option.item_selected.connect(func(item_idx: int) -> void:
		_play_click()
		var idx := _launch_playfield.selected_pad_idx
		_launch_engine.set_pad_field(idx, "quality", _edit_quality_option.get_item_id(item_idx))
		_sync_launch_editor_ui()
	)
	_edit_prog_option.item_selected.connect(func(item_idx: int) -> void:
		_play_click()
		var idx := _launch_playfield.selected_pad_idx
		_launch_engine.set_pad_field(idx, "prog_preset", _edit_prog_option.get_item_id(item_idx))
		_sync_launch_editor_ui()
	)
	_edit_latch_btn.pressed.connect(func() -> void:
		_play_click()
		var idx := _launch_playfield.selected_pad_idx
		var cur_l := bool(_launch_engine.get_pad(idx).get("latch", true))
		_launch_engine.set_pad_field(idx, "latch", not cur_l)
		_sync_launch_editor_ui()
	)
	_edit_loop_option.item_selected.connect(func(item_idx: int) -> void:
		_play_click()
		var idx := _launch_playfield.selected_pad_idx
		_launch_engine.set_pad_field(idx, "loop_preset", _edit_loop_option.get_item_id(item_idx))
		_sync_launch_editor_ui()
	)
	_edit_capture_btn.pressed.connect(func() -> void:
		_play_preset_chime()
		var idx := _launch_playfield.selected_pad_idx
		_launch_capture_flash_text = _launch_engine.capture_current_to_pad(idx)
		_launch_capture_flash_timer = 1.6
		_sync_launch_editor_ui()
		_refresh_ui_state()
	)
	_edit_color_btn.pressed.connect(func() -> void:
		_play_click()
		var idx := _launch_playfield.selected_pad_idx
		var cur_c := int(_launch_engine.get_pad(idx).get("color_idx", 0))
		_launch_engine.set_pad_field(idx, "color_idx", (cur_c + 1) % LaunchPadEngine.PAD_COLORS.size())
		_sync_launch_editor_ui()
	)
	_edit_label_input.set_meta(&"text_entry_title", "PAD LABEL")
	_edit_label_input.set_meta(&"text_entry_action", "SET")
	_edit_label_input.text_submitted.connect(func(txt: String) -> void:
		_edit_label_input.release_focus()
		var idx := _launch_playfield.selected_pad_idx
		_launch_engine.set_pad_field(idx, "label", txt.strip_edges())
		_sync_launch_editor_ui()
	)
	_edit_test_btn.pressed.connect(func() -> void:
		var idx := _launch_playfield.selected_pad_idx
		_launch_engine.press_pad(idx)
	)


func _sync_master_spatial() -> void:
	_synth.spatial_x = _spatial_x
	_synth.spatial_z = _spatial_z
	_synth.stereo_width = _stereo_width
	_beat.spatial_x = _spatial_x
	_beat.spatial_z = _spatial_z
	_beat.stereo_width = _stereo_width
	if _spatial_pad != null:
		_spatial_pad.set_spatial_state(_spatial_x, _spatial_z, _stereo_width, _spatial_auto_pan, _accent_color)


func _sync_master_compressor() -> void:
	_master_comp_threshold_db = clampf(_master_comp_threshold_db, -36.0, 0.0)
	_master_comp_ratio = clampf(_master_comp_ratio, 1.5, 12.0)
	_master_comp_attack_ms = clampf(_master_comp_attack_ms, 0.5, 50.0)
	_master_comp_release_ms = clampf(_master_comp_release_ms, 20.0, 500.0)
	_master_comp_makeup_db = clampf(_master_comp_makeup_db, 0.0, 18.0)
	if _master_bus_comp != null and _master_bus_comp_idx >= 0:
		var en_i := 1 if _master_comp_enabled else 0
		if en_i != _last_comp_bus_enabled:
			_last_comp_bus_enabled = en_i
			AudioServer.set_bus_effect_enabled(0, _master_bus_comp_idx, _master_comp_enabled)
		if absf(_master_comp_threshold_db - _last_comp_thresh) > 0.01:
			_last_comp_thresh = _master_comp_threshold_db
			_master_bus_comp.threshold = _master_comp_threshold_db
		if absf(_master_comp_ratio - _last_comp_ratio) > 0.01:
			_last_comp_ratio = _master_comp_ratio
			_master_bus_comp.ratio = _master_comp_ratio
		if absf(_master_comp_attack_ms - _last_comp_attack) > 0.01:
			_last_comp_attack = _master_comp_attack_ms
			_master_bus_comp.attack_us = clampf(_master_comp_attack_ms * 1000.0, 500.0, 50000.0)
		if absf(_master_comp_release_ms - _last_comp_release) > 0.05:
			_last_comp_release = _master_comp_release_ms
			_master_bus_comp.release_ms = _master_comp_release_ms
		if absf(_master_comp_makeup_db - _last_comp_makeup) > 0.01:
			_last_comp_makeup = _master_comp_makeup_db
			_master_bus_comp.gain = _master_comp_makeup_db
		_master_bus_comp.mix = 1.0


func _sync_master_output() -> void:
	_master_input_gain_db = clampf(_master_input_gain_db, -12.0, 12.0)
	_master_tube_drive = clampf(_master_tube_drive, 0.0, 1.0)
	_master_ceiling_db = clampf(_master_ceiling_db, -6.0, -0.1)
	_synth.master_input_gain_db = _master_input_gain_db
	_synth.master_tube_drive = _master_tube_drive
	_synth.master_limiter_enabled = _master_limiter_enabled
	_synth.master_ceiling_db = _master_ceiling_db
	_beat.master_input_gain_db = _master_input_gain_db
	_beat.master_tube_drive = _master_tube_drive
	_beat.master_limiter_enabled = _master_limiter_enabled
	_beat.master_ceiling_db = _master_ceiling_db
	if _master_bus_limiter != null and _master_bus_limiter_idx >= 0:
		var lim_en_i := 1 if _master_limiter_enabled else 0
		if lim_en_i != _last_lim_bus_enabled:
			_last_lim_bus_enabled = lim_en_i
			AudioServer.set_bus_effect_enabled(0, _master_bus_limiter_idx, _master_limiter_enabled)
		if absf(_master_ceiling_db - _last_lim_bus_ceil) > 0.01:
			_last_lim_bus_ceil = _master_ceiling_db
			_master_bus_limiter.ceiling_db = _master_ceiling_db
			_master_bus_limiter.threshold_db = clampf(_master_ceiling_db - 0.8, -12.0, -0.2)


func _apply_lfo_preset(idx: int) -> void:
	var p: Dictionary = SynthPresets.LFO_PRESETS[clampi(idx, 0, SynthPresets.LFO_PRESETS.size() - 1)]
	_synth.lfo1_enabled = bool(p["l1_on"])
	_synth.lfo1_waveform = int(p["l1_wf"])
	_synth.lfo1_sync = bool(p["l1_sync"])
	_synth.lfo1_rate_hz = float(p["l1_hz"])
	_synth.lfo1_sync_div = int(p["l1_div"])
	_synth.lfo1_to_cutoff = float(p["l1_cut"])
	_synth.lfo1_to_pitch = float(p["l1_pit"])
	_synth.lfo1_to_pan = float(p["l1_pan"])
	_synth.lfo2_enabled = bool(p["l2_on"])
	_synth.lfo2_waveform = int(p["l2_wf"])
	_synth.lfo2_sync = bool(p["l2_sync"])
	_synth.lfo2_rate_hz = float(p["l2_hz"])
	_synth.lfo2_sync_div = int(p["l2_div"])
	_synth.lfo2_to_cutoff = float(p["l2_cut"])
	_synth.lfo2_to_pitch = float(p["l2_pit"])
	_synth.lfo2_to_pan = float(p["l2_pan"])
	_lfo_preset_option.select(clampi(idx, 0, SynthPresets.LFO_PRESETS.size() - 1))
	_refresh_ui_state()


func _set_xy_pad_mode(enabled: bool) -> void:
	if _xy_pad_mode == enabled:
		return
	if enabled:
		_playfield.release_non_drone_pointers()
		if _air_theremin.enabled:
			_air_theremin.set_enabled(false)
		if _playfield.harp_mode:
			_playfield.set_harp_mode(false)
		if _playfield.theremin_mode:
			_playfield.set_theremin_mode(false)
		_sync_preset_morph_pair()
		if _xy_playfield.pad_mode == XyPerformancePad.PadMode.PRESET_MORPH:
			_xy_playfield.set_pad_mode(XyPerformancePad.PadMode.PRESET_MORPH)
	else:
		_xy_playfield.release_non_latched_pointers()
		_synth.set_morph_audition(false)
		_synth.set_preset_morph(false, _xy_playfield.composite_x, _xy_playfield.composite_y, _xy_playfield.morph_y_target)
	_xy_pad_mode = enabled
	var is_synth := (_active_tab == ActiveTab.SYNTH)
	_playfield.visible = is_synth and not _xy_pad_mode
	_xy_playfield.visible = is_synth and _xy_pad_mode
	_xy_bar_panel.visible = is_synth and _xy_pad_mode
	_update_playfield_offsets()


func _set_xy_submode(mode: int) -> void:
	var target_mode := clampi(mode, XyPerformancePad.PadMode.AXES, XyPerformancePad.PadMode.PRESET_MORPH)
	if target_mode == XyPerformancePad.PadMode.PRESET_MORPH:
		_sync_preset_morph_pair()
	else:
		_synth.set_morph_audition(false)
	_xy_playfield.set_pad_mode(target_mode)
	if not _xy_pad_mode:
		_synth.set_preset_morph(false, _xy_playfield.composite_x, _xy_playfield.composite_y, _xy_playfield.morph_y_target)
	_update_hint_text(false)
	_refresh_ui_state()
	_update_playfield_offsets()


func _update_hint_text(reveal: bool = false) -> void:
	var is_touch := DisplayServer.is_touchscreen_available() or OS.has_feature("web_android") or OS.has_feature("web_ios")
	if _active_tab == ActiveTab.SYNTH:
		if _xy_pad_mode:
			if _xy_playfield.pad_mode == XyPerformancePad.PadMode.PRESET_MORPH:
				_hint_label.text = "DRAG X TO MORPH STATE A <-> B  ·  Y = MACRO  ·  TAP AUDITION TO HEAR" if is_touch else "DRAG X TO MORPH STATE A <-> B  ·  Y = EXPRESSION MACRO  ·  AUDITION OR A-K KEYS PLAY"
			else:
				_hint_label.text = "MULTI-TOUCH TO MORPH X & Y  ·  TAP LATCH TO LOCK NODES" if is_touch else "MULTI-TOUCH TO MORPH X & Y  ·  TOGGLE LATCH TO LOCK NODES  ·  A-K PLAYS NOTES"
		elif _playfield.theremin_mode:
			if _air_theremin.enabled:
				_hint_label.text = "AIR CAM ACTIVE  ·  WAVE HAND (X = PITCH · Y = VOLUME)  ·  HOVER FALLBACK IF NO CAM"
			else:
				_hint_label.text = "GLIDE X = CONTINUOUS PITCH  ·  Y = SMOOTH VOLUME  ·  TAP AIR CAM FOR HAND TRACKING"
		elif _playfield.harp_mode:
			_hint_label.text = "SWIPE SPEED = PLUCK SNAP  ·  HOLD & PULL BEAM = BEND / VIBRATO  ·  Y = FILTER BRIGHTNESS"
		else:
			_hint_label.text = "MULTI-TOUCH TO PLAY  ·  TILT PHONE FOR GYRO MOD  ·  BEAT PAD & SEQ SYNC TO BPM" if is_touch else "TOUCH & DRAG TO PLAY  ·  A-K KEYS  ·  TAB CYCLES SYNTH / BEAT PAD / SEQ / LAUNCH"
	elif _active_tab == ActiveTab.BEAT_PAD:
		_hint_label.text = "TAP STEPS TO EDIT VELOCITY  ·  TAP LANES TO MUTE  ·  DRAG XY PAD TO SCULPT"
	elif _active_tab == ActiveTab.LAUNCH_PADS:
		_hint_label.visible = false
		return
	else:
		_hint_label.text = "TAP OR DRAG STEPS TO PAINT MELODIES & BEATS  ·  OVERDUB REC  ·  EXPORT .MID FOR DAW"
	if reveal:
		_hint_alpha = 1.0
		_hint_fading = false
		_hint_label.visible = true
		_hint_label.modulate.a = 1.0
	elif _hint_alpha > 0.01:
		_hint_label.visible = true


func _switch_tab(tab: int) -> void:
	_active_tab = tab
	var is_synth := (tab == ActiveTab.SYNTH)
	var is_beat := (tab == ActiveTab.BEAT_PAD)
	var is_seq := (tab == ActiveTab.SEQ_LOOP)
	var is_launch := (tab == ActiveTab.LAUNCH_PADS)

	if not is_beat:
		_beat_playfield.release_active_pointers()
	if not is_synth:
		if _air_theremin.enabled:
			_air_theremin.set_enabled(false)
		_playfield.release_non_drone_pointers()
		_xy_playfield.release_non_latched_pointers()
		_synth.set_morph_audition(false)
	if not is_seq:
		_seq_playfield.release_active_pointers()
	if not is_launch:
		_launch_playfield.release_active_pointers()

	_playfield.visible = is_synth and not _xy_pad_mode
	_xy_playfield.visible = is_synth and _xy_pad_mode
	_xy_bar_panel.visible = is_synth and _xy_pad_mode
	_beat_playfield.visible = is_beat
	_seq_playfield.visible = is_seq
	_launch_playfield.visible = is_launch
	_spectrum_viz.beat_mode = is_beat
	if _spectrum_eq_bar != null:
		_spectrum_eq_bar.beat_mode = is_beat
	_synth_rack.visible = is_synth
	_beat_rack.visible = is_beat
	_seq_rack.visible = is_seq
	_launch_rack.visible = is_launch
	_synth_quick_box.visible = is_synth
	_beat_quick_box.visible = is_beat or is_seq or is_launch

	if is_seq:
		_seq_playfield.queue_redraw()
	if is_launch:
		if _launch_playfield.edit_mode:
			_sync_launch_editor_ui()
		_launch_playfield.queue_redraw()

	_update_hint_text(false)
	_update_playfield_offsets()
	_refresh_ui_state()

	var tel := get_node_or_null("/root/AppTelemetry")
	if tel != null:
		tel.track("view_changed", {"view": ["synth", "beat", "seq", "launch"][clampi(tab, 0, 3)]})


func _sync_launch_editor_ui() -> void:
	var idx := _launch_playfield.selected_pad_idx
	var pad := _launch_engine.get_pad(idx)
	var role := int(pad.get("role", LaunchPadEngine.PadRole.CHORD))
	var is_chord := (role == LaunchPadEngine.PadRole.CHORD)
	var cm := int(pad.get("chord_mode", LaunchPadEngine.ChordPlayMode.SINGLE))
	var is_prog := (cm == LaunchPadEngine.ChordPlayMode.PROGRESSION)
	var pad_col := _launch_engine.get_pad_color(idx)

	_edit_pad_badge.text = "PAD %02d" % (idx + 1)
	_edit_pad_badge.add_theme_color_override("font_color", pad_col)
	_edit_role_btn.text = "CHORD" if is_chord else "LOOP"
	_edit_chord_box.visible = is_chord
	_edit_loop_box.visible = not is_chord

	if is_chord:
		_edit_chord_mode_btn.text = "PROG" if is_prog else "SINGLE"
		_edit_root_option.visible = not is_prog
		_edit_quality_option.visible = not is_prog
		_edit_prog_option.visible = is_prog
		var r_idx := _edit_root_option.get_item_index(int(pad.get("root", 0)))
		if r_idx >= 0:
			_edit_root_option.select(r_idx)
		var q_idx := _edit_quality_option.get_item_index(int(pad.get("quality", 0)))
		if q_idx >= 0:
			_edit_quality_option.select(q_idx)
		var p_idx := _edit_prog_option.get_item_index(int(pad.get("prog_preset", 0)))
		if p_idx >= 0:
			_edit_prog_option.select(p_idx)
		_edit_latch_btn.text = "LATCH" if bool(pad.get("latch", true)) else "HOLD"
	else:
		var l_idx := _edit_loop_option.get_item_index(int(pad.get("loop_preset", 0)))
		if l_idx >= 0:
			_edit_loop_option.select(l_idx)

	if get_viewport().gui_get_focus_owner() != _edit_label_input:
		_edit_label_input.text = str(pad.get("label", ""))


func _switch_synth_sub_tab(sub: int) -> void:
	_active_sub_tab = sub
	_page_main.visible = (sub == SynthSubTab.MAIN)
	_page_osc.visible = (sub == SynthSubTab.OSC)
	_page_lfo.visible = (sub == SynthSubTab.LFO)
	_page_arp.visible = (sub == SynthSubTab.ARP)
	_page_fx.visible = (sub == SynthSubTab.FX)
	if not _rack_expanded:
		_rack_expanded = true
		_row2_stack.visible = true
		_rack_toggle_btn.text = "FX -"
	_update_playfield_offsets()
	_refresh_ui_state()


func _update_playfield_offsets() -> void:
	var expanded := _rack_expanded if _active_tab == ActiveTab.SYNTH else _beat_rack_expanded
	var bottom_off := -114.0 if expanded else -58.0
	if expanded and _active_tab == ActiveTab.SYNTH:
		if _active_sub_tab == SynthSubTab.FX:
			bottom_off = -250.0
		elif _active_sub_tab == SynthSubTab.MAIN:
			bottom_off = -170.0
		elif _active_sub_tab == SynthSubTab.LFO:
			bottom_off = -144.0
		elif _active_sub_tab == SynthSubTab.ARP:
			bottom_off = -174.0
	_playfield.offset_bottom = bottom_off
	_beat_playfield.offset_bottom = bottom_off
	_xy_playfield.offset_top = 108.0
	_xy_playfield.offset_bottom = bottom_off
	_seq_playfield.offset_top = 60.0
	_seq_playfield.offset_bottom = -74.0
	_launch_playfield.offset_top = 60.0
	_launch_playfield.offset_bottom = -112.0 if _launch_playfield.edit_mode else -74.0
	call_deferred("_sync_playfield_offsets_from_panels")


func _sync_playfield_offsets_from_panels() -> void:
	if not is_inside_tree() or _top_panel == null or _bottom_panel == null:
		return
	var top_h := maxf(_top_panel.size.y + 14.0, 60.0)
	var bot_h := maxf(_bottom_panel.size.y + 14.0, 58.0)
	var xy_top := top_h + (_xy_bar_panel.size.y + 8.0 if _xy_bar_panel.visible else 48.0)
	_playfield.offset_top = top_h
	_playfield.offset_bottom = -bot_h
	_beat_playfield.offset_top = top_h
	_beat_playfield.offset_bottom = -bot_h
	_xy_playfield.offset_top = xy_top
	_xy_playfield.offset_bottom = -bot_h
	_seq_playfield.offset_top = top_h
	_seq_playfield.offset_bottom = -bot_h
	_launch_playfield.offset_top = top_h
	_launch_playfield.offset_bottom = -bot_h
	if _tuner_panel != null:
		_tuner_panel.set_top_clearance(top_h)
	if _midi_panel != null:
		_midi_panel.set_top_clearance(top_h)
	if _hint_label != null:
		var avail_h := get_viewport_rect().size.y - top_h - bot_h
		if avail_h < 105.0:
			_hint_label.anchor_top = 0.5
			_hint_label.anchor_bottom = 0.5
			_hint_label.offset_top = -12.0
			_hint_label.offset_bottom = 12.0
		else:
			_hint_label.anchor_top = 1.0
			_hint_label.anchor_bottom = 1.0
			_hint_label.offset_top = -76.0
			_hint_label.offset_bottom = -50.0


func _lfo_norm_to_hz(norm_v: float) -> float:
	return clampf(0.10 * pow(160.0, clampf(norm_v, 0.0, 1.0)), 0.10, 16.0)


func _lfo_hz_to_norm(hz: float) -> float:
	return clampf(log(clampf(hz, 0.10, 16.0) / 0.10) / log(160.0), 0.0, 1.0)


func _res_sweep_norm_to_hz(norm_v: float) -> float:
	return clampf(0.08 * pow(100.0, clampf(norm_v, 0.0, 1.0)), 0.08, 8.0)


func _res_sweep_hz_to_norm(hz: float) -> float:
	return clampf(log(clampf(hz, 0.08, 8.0) / 0.08) / log(100.0), 0.0, 1.0)


func _trigger_mood_morph(raw_text: String) -> void:
	var txt := raw_text.strip_edges()
	if txt.is_empty():
		_play_click()
		_mood_label_text = "TONE: TYPE A MOOD"
		_mood_badge_color = Color(0.82, 0.65, 1.0, 0.90)
		_refresh_ui_state()
		return

	_play_preset_chime()
	var target: Dictionary = MoodAnalyzer.analyze_text(txt)

	# Snapshot current continuous parameters for silky 1.05s morphing
	_mood_morph_start = {
		"filter_cutoff": _synth.filter_cutoff,
		"filter_res": _synth.filter_res,
		"filter_env_amt": _synth.filter_env_amt,
		"sub_level": _synth.sub_level,
		"detune": _synth.detune,
		"glide_amount": _synth.glide_amount,
		"env_attack": _synth.env_attack,
		"env_release": _synth.env_release,
		"overdrive": _synth.overdrive,
		"bitcrush": _synth.bitcrush,
		"vinyl_warmth": _synth.vinyl_warmth,
		"vinyl_crackle": _synth.vinyl_crackle,
		"chorus_mix": _synth.chorus_mix,
		"reverb_mix": _synth.reverb_mix,
		"echo_mix": _synth.echo_mix,
		"echo_feedback": _synth.echo_feedback,
		"delay_damping": _synth.delay_damping,
		"lfo1_rate_hz": _synth.lfo1_rate_hz,
		"lfo1_to_cutoff": _synth.lfo1_to_cutoff,
		"lfo1_to_pitch": _synth.lfo1_to_pitch,
		"lfo1_to_pan": _synth.lfo1_to_pan,
		"lfo2_rate_hz": _synth.lfo2_rate_hz,
		"lfo2_to_cutoff": _synth.lfo2_to_cutoff,
		"lfo2_to_pitch": _synth.lfo2_to_pitch,
		"lfo2_to_pan": _synth.lfo2_to_pan,
		"bpm": _beat.bpm,
	}
	_mood_morph_target = target
	_mood_start_accent = _patch_accent_color
	_mood_target_accent = target.get("accent", Color(0.10, 0.92, 1.0))

	# Apply discrete parameters cleanly (SynthEngine crossfades waveform, filter mode, reverb & delay click-free!)
	_synth.waveform = int(target.get("waveform", _synth.waveform))
	_synth.scale_mode = int(target.get("scale_mode", _synth.scale_mode))
	_synth.octave = clampi(int(target.get("octave", 0)), -2, 2)
	_synth.filter_mode = int(target.get("filter_mode", _synth.filter_mode))
	_synth.set_reverb_preset(int(target.get("reverb_preset", SynthPresets.ReverbPreset.HALL)), false)
	_synth.echo_enabled = bool(target.get("echo_enabled", true))
	_synth.delay_sync_mode = int(target.get("delay_sync_mode", SynthEngine.DelaySyncMode.DOTTED_EIGHTH))
	_synth.delay_ping_pong = bool(target.get("delay_ping_pong", true))
	_synth.vinyl_enabled = bool(target.get("vinyl_enabled", false))
	_synth.arp_enabled = bool(target.get("arp_enabled", false))
	_synth.arp_mode = int(target.get("arp_mode", _synth.arp_mode))
	_synth.arp_rate = int(target.get("arp_rate", _synth.arp_rate))
	_synth.lfo1_enabled = true
	_synth.lfo1_waveform = int(target.get("lfo1_waveform", SynthEngine.LfoWaveform.SINE))
	_synth.lfo1_sync = bool(target.get("lfo1_sync", false))
	_synth.lfo1_sync_div = int(target.get("lfo1_sync_div", 2))
	_synth.lfo2_enabled = true
	_synth.lfo2_waveform = int(target.get("lfo2_waveform", SynthEngine.LfoWaveform.TRIANGLE))
	_synth.lfo2_sync = bool(target.get("lfo2_sync", true))
	_synth.lfo2_sync_div = int(target.get("lfo2_sync_div", 1))
	_synth.refresh_voice_pitches()

	_mood_morph_active = true
	_mood_morph_t = 0.0
	_mood_label_text = "TONE: %s" % str(target.get("label", "COSMIC"))
	_mood_badge_color = _mood_target_accent
	_mood_badge_label.tooltip_text = str(target.get("subtitle", ""))
	_refresh_ui_state()


func _step_mood_morph(delta: float) -> void:
	if not _mood_morph_active:
		return
	_mood_morph_t = minf(_mood_morph_t + delta, _mood_morph_dur)
	var raw_u := clampf(_mood_morph_t / maxf(_mood_morph_dur, 0.05), 0.0, 1.0)
	# Smooth cubic ease-out curve
	var u := 1.0 - pow(1.0 - raw_u, 3.0)

	_synth.filter_cutoff = lerpf(float(_mood_morph_start["filter_cutoff"]), float(_mood_morph_target["filter_cutoff"]), u)
	_synth.filter_res = lerpf(float(_mood_morph_start["filter_res"]), float(_mood_morph_target["filter_res"]), u)
	_synth.filter_env_amt = lerpf(float(_mood_morph_start["filter_env_amt"]), float(_mood_morph_target["filter_env_amt"]), u)
	_synth.sub_level = lerpf(float(_mood_morph_start["sub_level"]), float(_mood_morph_target["sub_level"]), u)
	_synth.detune = lerpf(float(_mood_morph_start["detune"]), float(_mood_morph_target["detune"]), u)
	_synth.glide_amount = lerpf(float(_mood_morph_start["glide_amount"]), float(_mood_morph_target["glide_amount"]), u)
	_synth.env_attack = lerpf(float(_mood_morph_start["env_attack"]), float(_mood_morph_target["env_attack"]), u)
	_synth.env_release = lerpf(float(_mood_morph_start["env_release"]), float(_mood_morph_target["env_release"]), u)
	_synth.overdrive = lerpf(float(_mood_morph_start["overdrive"]), float(_mood_morph_target["overdrive"]), u)
	_synth.bitcrush = lerpf(float(_mood_morph_start["bitcrush"]), float(_mood_morph_target["bitcrush"]), u)
	_synth.vinyl_warmth = lerpf(float(_mood_morph_start["vinyl_warmth"]), float(_mood_morph_target["vinyl_warmth"]), u)
	_synth.vinyl_crackle = lerpf(float(_mood_morph_start["vinyl_crackle"]), float(_mood_morph_target["vinyl_crackle"]), u)
	_synth.chorus_mix = lerpf(float(_mood_morph_start["chorus_mix"]), float(_mood_morph_target["chorus_mix"]), u)
	_synth.reverb_mix = lerpf(float(_mood_morph_start["reverb_mix"]), float(_mood_morph_target["reverb_mix"]), u)
	_synth.echo_mix = lerpf(float(_mood_morph_start["echo_mix"]), float(_mood_morph_target["echo_mix"]), u)
	_synth.echo_feedback = lerpf(float(_mood_morph_start["echo_feedback"]), float(_mood_morph_target["echo_feedback"]), u)
	_synth.delay_damping = lerpf(float(_mood_morph_start["delay_damping"]), float(_mood_morph_target["delay_damping"]), u)
	_synth.lfo1_rate_hz = lerpf(float(_mood_morph_start["lfo1_rate_hz"]), float(_mood_morph_target["lfo1_rate_hz"]), u)
	_synth.lfo1_to_cutoff = lerpf(float(_mood_morph_start["lfo1_to_cutoff"]), float(_mood_morph_target["lfo1_to_cutoff"]), u)
	_synth.lfo1_to_pitch = lerpf(float(_mood_morph_start["lfo1_to_pitch"]), float(_mood_morph_target["lfo1_to_pitch"]), u)
	_synth.lfo1_to_pan = lerpf(float(_mood_morph_start["lfo1_to_pan"]), float(_mood_morph_target["lfo1_to_pan"]), u)
	_synth.lfo2_rate_hz = lerpf(float(_mood_morph_start["lfo2_rate_hz"]), float(_mood_morph_target["lfo2_rate_hz"]), u)
	_synth.lfo2_to_cutoff = lerpf(float(_mood_morph_start["lfo2_to_cutoff"]), float(_mood_morph_target["lfo2_to_cutoff"]), u)
	_synth.lfo2_to_pitch = lerpf(float(_mood_morph_start["lfo2_to_pitch"]), float(_mood_morph_target["lfo2_to_pitch"]), u)
	_synth.lfo2_to_pan = lerpf(float(_mood_morph_start["lfo2_to_pan"]), float(_mood_morph_target["lfo2_to_pan"]), u)
	_beat.set_bpm(lerpf(float(_mood_morph_start["bpm"]), float(_mood_morph_target["bpm"]), u))

	_patch_accent_color = _mood_start_accent.lerp(_mood_target_accent, u)
	_sync_visual_palette()

	if raw_u >= 1.0:
		_mood_morph_active = false
		_refresh_ui_state()
	else:
		_sync_all_sliders()


func _sync_visual_palette() -> void:
	var pal: Dictionary = SynthPresets.get_color_palette(_active_palette_idx)
	var is_auto := bool(pal.get("auto", true))
	var primary: Color = _patch_accent_color if is_auto else pal.get("primary", Color(0.10, 0.92, 1.0))
	var secondary: Color = _patch_accent_color.lerp(Color(0.24, 0.52, 1.0), 0.55) if is_auto else pal.get("secondary", Color(0.24, 0.52, 1.0))
	var tertiary: Color = Color(0.95, 0.22, 0.88) if is_auto else pal.get("tertiary", Color(0.95, 0.22, 0.88))
	_accent_color = primary
	_target_bg_tint = Color(1.0, 1.0, 1.0) if is_auto else pal.get("bg_tint", Color(1.0, 1.0, 1.0))

	_spectrum_viz.set_palette(primary, secondary, tertiary, not is_auto)
	if _spectrum_eq_bar != null:
		_spectrum_eq_bar.set_palette(primary, secondary, tertiary, not is_auto)
	_particle_swarm.set_palette(primary, secondary, tertiary)
	_gen_particles.set_palette(primary, secondary, tertiary)
	_playfield.set_palette(primary, secondary, tertiary, not is_auto)
	_beat_playfield.accent_color = _accent_color
	_xy_playfield.accent_color = _accent_color
	_seq_playfield.accent_color = _accent_color
	_launch_playfield.accent_color = _accent_color
	if _tuner_panel != null:
		_tuner_panel.set_palette(primary, secondary, tertiary)
	if _midi_panel != null:
		_midi_panel.set_palette(primary, secondary, tertiary)


func _apply_color_palette(idx: int, play_sfx: bool) -> void:
	_active_palette_idx = clampi(idx, 0, SynthPresets.COLOR_PALETTES.size() - 1)
	_sync_visual_palette()
	if play_sfx:
		_play_click()
	_refresh_ui_state()


func _rebuild_all_bank_presets() -> void:
	_all_bank_presets.clear()
	for fp in PresetBankData.get_factory_bank():
		_all_bank_presets.append(fp)
	for up in _user_presets:
		_all_bank_presets.append(up)
	_bank_preset_option.clear()
	_morph_a_option.clear()
	_morph_b_option.clear()
	for i in range(_all_bank_presets.size()):
		var sb_entry: Dictionary = _all_bank_presets[i]
		var cat := str(sb_entry.get("category", "PATCH"))
		var nm := str(sb_entry.get("name", "Patch"))
		var prefix := "★ " if bool(sb_entry.get("is_user", false)) else ""
		var label := "%s[%s] %s" % [prefix, cat, nm]
		_bank_preset_option.add_item(label, i)
		_morph_a_option.add_item(label, i)
		_morph_b_option.add_item(label, i)
	if _active_bank_idx >= 0 and _active_bank_idx < _all_bank_presets.size():
		_bank_preset_option.select(_active_bank_idx)
	elif _all_bank_presets.size() > 0:
		_bank_preset_option.select(0)
	if _all_bank_presets.size() > 0:
		_morph_a_idx = clampi(_morph_a_idx, 0, _all_bank_presets.size() - 1)
		_morph_b_idx = clampi(_morph_b_idx, 0, _all_bank_presets.size() - 1)
		_morph_a_option.select(_morph_a_idx)
		_morph_b_option.select(_morph_b_idx)
		_sync_preset_morph_pair()
	if _preset_browser != null:
		_preset_browser.update_bank(_all_bank_presets, _active_bank_idx, _accent_color, _favorite_ids)


func _sync_preset_morph_pair() -> void:
	if _all_bank_presets.is_empty():
		return
	_morph_a_idx = clampi(_morph_a_idx, 0, _all_bank_presets.size() - 1)
	_morph_b_idx = clampi(_morph_b_idx, 0, _all_bank_presets.size() - 1)
	var pa: Dictionary = _all_bank_presets[_morph_a_idx]
	var pb: Dictionary = _all_bank_presets[_morph_b_idx]
	_synth.set_preset_morph_states(pa, pb)
	var col_a: Color = pa.get("accent", PresetBankData.get_category_color(str(pa.get("category", "LEAD"))))
	var col_b: Color = pb.get("accent", PresetBankData.get_category_color(str(pb.get("category", "PAD"))))
	_xy_playfield.set_morph_presets_meta(
		str(pa.get("name", "Preset A")),
		str(pa.get("category", "PATCH")),
		col_a,
		str(pb.get("name", "Preset B")),
		str(pb.get("category", "PATCH")),
		col_b
	)
	_morph_a_lbl.add_theme_color_override("font_color", _xy_playfield.morph_preset_a_color)
	_morph_b_lbl.add_theme_color_override("font_color", _xy_playfield.morph_preset_b_color)
	if _morph_a_option.item_count > _morph_a_idx and _morph_a_option.selected != _morph_a_idx:
		_morph_a_option.select(_morph_a_idx)
	if _morph_b_option.item_count > _morph_b_idx and _morph_b_option.selected != _morph_b_idx:
		_morph_b_option.select(_morph_b_idx)


func _on_toggle_favorite_preset(preset_id: String) -> void:
	if preset_id.is_empty():
		return
	_play_click()
	if _favorite_ids.has(preset_id):
		_favorite_ids.erase(preset_id)
	else:
		_favorite_ids[preset_id] = true
	_save_favorite_presets()
	if _preset_browser != null:
		_preset_browser.update_bank(_all_bank_presets, _active_bank_idx, _accent_color, _favorite_ids)


func _save_favorite_presets() -> void:
	var fav_arr: Array = _favorite_ids.keys()
	if PillowfortStorage != null:
		PillowfortStorage.set_value("favorite_presets_v1", fav_arr)
	if not OS.has_feature("web"):
		var f := FileAccess.open("user://favorite_presets_v1.json", FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(fav_arr))
			f.close()


func _on_save_custom_preset(preset_name: String, category: String) -> void:
	var clean_name := preset_name.strip_edges().substr(0, 30)
	if clean_name.is_empty():
		clean_name = "Custom Patch %d" % (_user_presets.size() + 1)
	var cat_clean := category.strip_edges().to_upper()
	var snap := _synth.export_patch_snapshot(clean_name, cat_clean, _accent_color)
	_user_presets.append(snap)
	_rebuild_all_bank_presets()
	var new_idx := _all_bank_presets.size() - 1
	_apply_sound_bank_by_index(new_idx, true)
	_save_user_presets()
	if _preset_browser != null:
		_preset_browser.show_save_feedback("SAVED '%s'!" % clean_name)


func _on_delete_user_preset(preset_id: String) -> void:
	var removed := false
	for i in range(_user_presets.size() - 1, -1, -1):
		if str(_user_presets[i].get("id", "")) == preset_id:
			_user_presets.remove_at(i)
			removed = true
			break
	if not removed:
		return
	_play_click()
	_favorite_ids.erase(preset_id)
	if _active_bank_idx >= PresetBankData.get_factory_bank().size() + _user_presets.size():
		_active_bank_idx = maxi(PresetBankData.get_factory_bank().size() - 1, 0)
	_rebuild_all_bank_presets()
	_save_user_presets()
	_save_favorite_presets()
	_refresh_ui_state()
	if _preset_browser != null:
		_preset_browser.show_save_feedback("DELETED CUSTOM PATCH")


func _save_user_presets() -> void:
	var payload: Array = PresetBankData.serialize_user_presets(_user_presets)
	if PillowfortStorage != null:
		PillowfortStorage.set_value(PresetBankData.USER_PRESETS_STORAGE_KEY, payload)
	if not OS.has_feature("web"):
		var f := FileAccess.open(PresetBankData.USER_PRESETS_LOCAL_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(payload))
			f.close()


func _load_user_presets() -> void:
	var raw_data: Variant = null
	if PillowfortStorage != null:
		var res: Dictionary = await PillowfortStorage.get_value(PresetBankData.USER_PRESETS_STORAGE_KEY, null)
		if not is_inside_tree():
			return
		if res.get("ok", false) and res.get("data") is Array:
			raw_data = res["data"]
	if raw_data == null and not OS.has_feature("web") and FileAccess.file_exists(PresetBankData.USER_PRESETS_LOCAL_PATH):
		var f := FileAccess.open(PresetBankData.USER_PRESETS_LOCAL_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Array:
				raw_data = parsed
	if raw_data != null:
		_user_presets = PresetBankData.deserialize_user_presets(raw_data)

	# Load persisted favorite preset IDs
	var raw_favs: Variant = null
	if PillowfortStorage != null:
		var fres: Dictionary = await PillowfortStorage.get_value("favorite_presets_v1", null)
		if not is_inside_tree():
			return
		if fres.get("ok", false) and fres.get("data") is Array:
			raw_favs = fres["data"]
	if raw_favs == null and not OS.has_feature("web") and FileAccess.file_exists("user://favorite_presets_v1.json"):
		var ff := FileAccess.open("user://favorite_presets_v1.json", FileAccess.READ)
		if ff != null:
			var fparsed: Variant = JSON.parse_string(ff.get_as_text())
			ff.close()
			if fparsed is Array:
				raw_favs = fparsed
	_favorite_ids.clear()
	if raw_favs is Array:
		for fid in (raw_favs as Array):
			var s := str(fid).strip_edges()
			if not s.is_empty():
				_favorite_ids[s] = true

	_rebuild_all_bank_presets()


func _apply_sound_bank_by_index(idx: int, play_sfx: bool) -> void:
	_mood_morph_active = false
	if _all_bank_presets.is_empty():
		_rebuild_all_bank_presets()
	_active_bank_idx = clampi(idx, 0, _all_bank_presets.size() - 1)
	var entry: Dictionary = _all_bank_presets[_active_bank_idx]
	_active_preset_idx = -1
	var qid := str(entry.get("quick_id", ""))
	for i in range(SynthPresets.PRESETS.size()):
		if str(SynthPresets.PRESETS[i].get("id", "")) == qid:
			_active_preset_idx = i
			break
	_patch_accent_color = entry.get("accent", Color(0.10, 0.92, 1.0))
	_sync_visual_palette()
	_synth.apply_preset(entry)
	_bank_desc_label.text = str(entry.get("subtitle", ""))
	if play_sfx:
		_play_preset_chime()
	if _preset_browser != null and _preset_browser.visible:
		_preset_browser.update_bank(_all_bank_presets, _active_bank_idx, _accent_color, _favorite_ids)
	_refresh_ui_state()


func _apply_preset_by_index(idx: int, play_sfx: bool) -> void:
	_mood_morph_active = false
	_active_preset_idx = clampi(idx, 0, SynthPresets.PRESETS.size() - 1)
	_active_bank_idx = -1
	var preset: Dictionary = SynthPresets.PRESETS[_active_preset_idx]
	_patch_accent_color = preset.get("accent", Color(0.10, 0.92, 1.0))
	_sync_visual_palette()
	_synth.apply_preset(preset)
	_bank_desc_label.text = "Quick Patch · %s" % str(preset.get("full_name", ""))
	if play_sfx:
		_play_preset_chime()
	_refresh_ui_state()


func _refresh_ui_state() -> void:
	var active_sb := _make_active_pill_style(_accent_color)
	var beat_col := _beat.get_pattern_accent()
	var beat_sb := _make_active_pill_style(beat_col)
	var harp_sb := _make_active_pill_style(Color(0.14, 1.0, 0.72))
	var theremin_sb := _make_active_pill_style(Color(0.24, 0.88, 1.0))
	var magenta_sb := _make_active_pill_style(Color(0.95, 0.24, 0.85))
	var lime_sb := _make_active_pill_style(Color(0.45, 0.98, 0.28))
	var violet_sb := _make_active_pill_style(Color(0.68, 0.38, 1.0))
	var amber_sb := _make_active_pill_style(Color(1.0, 0.62, 0.14))
	var red_sb := _make_active_pill_style(Color(1.0, 0.24, 0.34))

	# Curated Sound Bank, Color Palette Theme & Particle Swarm controls
	if _active_bank_idx >= 0 and _active_bank_idx < _bank_preset_option.item_count and _bank_preset_option.selected != _active_bank_idx:
		_bank_preset_option.select(_active_bank_idx)
	_bank_browse_btn.text = "BROWSE (%d)" % _all_bank_presets.size()
	_set_pill_active(_bank_browse_btn, _preset_browser != null and _preset_browser.visible, active_sb)
	if _palette_option.selected != _active_palette_idx:
		_palette_option.select(_active_palette_idx)
	var swarm_mode_name: String = ParticleSwarmVisualizer.MODE_NAMES[clampi(_particle_swarm.swarm_mode, 0, ParticleSwarmVisualizer.MODE_NAMES.size() - 1)]
	_swarm_btn.text = "SWARM: %s" % swarm_mode_name
	_set_pill_active(_swarm_btn, _particle_swarm.swarm_mode != ParticleSwarmVisualizer.SwarmMode.OFF, active_sb)

	var gen_mode_name: String = GenerativeParticleVisualizer.MODE_NAMES[clampi(_gen_particles.gen_mode, 0, GenerativeParticleVisualizer.MODE_NAMES.size() - 1)]
	_gen_particles_btn.text = "GEN: %s" % gen_mode_name
	_set_pill_active(_gen_particles_btn, _gen_particles.gen_mode != GenerativeParticleVisualizer.GenMode.OFF, magenta_sb)

	var viz_mode_name: String = SpectrumVisualizer.VIZ_MODE_NAMES[clampi(_spectrum_viz.viz_mode, 0, SpectrumVisualizer.VIZ_MODE_NAMES.size() - 1)]
	_viz_mode_btn.text = "VIZ: %s" % viz_mode_name
	_set_pill_active(_viz_mode_btn, _spectrum_viz.viz_mode != SpectrumVisualizer.VizMode.SPECTRUM, theremin_sb)
	_playfield.hide_playfield_scope = (_spectrum_viz.viz_mode != SpectrumVisualizer.VizMode.SPECTRUM)

	# Main Tab Switcher
	_set_pill_active(_synth_tab_btn, _active_tab == ActiveTab.SYNTH, active_sb)
	_set_pill_active(_beat_tab_btn, _active_tab == ActiveTab.BEAT_PAD, beat_sb)
	_set_pill_active(_seq_tab_btn, _active_tab == ActiveTab.SEQ_LOOP, red_sb if _step_seq.recording else harp_sb)
	_seq_tab_btn.text = "● SEQ" if _step_seq.recording else ("▶ SEQ" if _step_seq.playing else "SEQ")
	var launch_live := _launch_engine.has_any_active_or_queued()
	_set_pill_active(_launch_tab_btn, _active_tab == ActiveTab.LAUNCH_PADS, magenta_sb if launch_live else violet_sb)
	_launch_tab_btn.text = "▶ LAUNCH" if launch_live else "LAUNCH"

	# Programmable Launch Pads Rack & Pad Editor state
	for i in range(_launch_quant_buttons.size()):
		_set_pill_active(_launch_quant_buttons[i], i == _launch_engine.quantize_mode, active_sb)
	_set_pill_active(_launch_solo_btn, _launch_engine.chord_solo_mode, violet_sb)
	_launch_solo_btn.text = "CHORD SOLO" if _launch_engine.chord_solo_mode else "CHORD STACK"
	_set_pill_active(_launch_edit_btn, _launch_playfield.edit_mode, amber_sb)
	_launch_edit_btn.text = "DONE EDIT" if _launch_playfield.edit_mode else "EDIT PADS"
	_set_pill_active(_launch_stop_all_btn, launch_live, red_sb)
	if _launch_playfield.edit_mode:
		var sel_idx := _launch_playfield.selected_pad_idx
		var sel_pad := _launch_engine.get_pad(sel_idx)
		var sel_is_chord := int(sel_pad.get("role", LaunchPadEngine.PadRole.CHORD)) == LaunchPadEngine.PadRole.CHORD
		var sel_col := _launch_engine.get_pad_color(sel_idx)
		_set_pill_active(_edit_role_btn, true, magenta_sb if sel_is_chord else lime_sb)
		_set_pill_active(_edit_chord_mode_btn, int(sel_pad.get("chord_mode", 0)) == LaunchPadEngine.ChordPlayMode.PROGRESSION, violet_sb)
		_set_pill_active(_edit_latch_btn, bool(sel_pad.get("latch", true)), active_sb)
		_set_pill_active(_edit_color_btn, true, _make_active_pill_style(sel_col))
		if _launch_capture_flash_timer > 0.0:
			_edit_capture_btn.text = _launch_capture_flash_text
			_set_pill_active(_edit_capture_btn, true, harp_sb)
		else:
			_edit_capture_btn.text = "CAPTURE"
			_set_pill_active(_edit_capture_btn, false, harp_sb)

	# Synth Sub-Rack Tabs
	_set_pill_active(_sub_main_btn, _active_sub_tab == SynthSubTab.MAIN, active_sb)
	_set_pill_active(_sub_osc_btn, _active_sub_tab == SynthSubTab.OSC, active_sb)
	_set_pill_active(_sub_lfo_btn, _active_sub_tab == SynthSubTab.LFO, theremin_sb)
	_set_pill_active(_sub_arp_btn, _active_sub_tab == SynthSubTab.ARP, violet_sb)
	_set_pill_active(_sub_fx_btn, _active_sub_tab == SynthSubTab.FX, magenta_sb)

	# Dual-LFO Modulation Matrix controls
	var lfo1_sb := _make_active_pill_style(Color(0.10, 0.92, 1.0))
	var lfo2_sb := _make_active_pill_style(Color(0.98, 0.28, 0.86))
	_set_pill_active(_lfo1_toggle_btn, _synth.lfo1_enabled, lfo1_sb)
	_set_pill_active(_lfo1_sync_btn, _synth.lfo1_sync, lfo1_sb)
	_lfo1_sync_btn.text = "SYNC" if _synth.lfo1_sync else "FREE"
	for i in range(_lfo1_wave_buttons.size()):
		_set_pill_active(_lfo1_wave_buttons[i], i == _synth.lfo1_waveform, lfo1_sb)

	_set_pill_active(_lfo2_toggle_btn, _synth.lfo2_enabled, lfo2_sb)
	_set_pill_active(_lfo2_sync_btn, _synth.lfo2_sync, lfo2_sb)
	_lfo2_sync_btn.text = "SYNC" if _synth.lfo2_sync else "FREE"
	for i in range(_lfo2_wave_buttons.size()):
		_set_pill_active(_lfo2_wave_buttons[i], i == _synth.lfo2_waveform, lfo2_sb)

	# Generative Mood prompt bar badge & MORPH button
	_set_pill_active(_mood_apply_btn, _mood_morph_active, _make_active_pill_style(_mood_badge_color))
	_mood_apply_btn.text = "MORPH..." if _mood_morph_active else "MORPH"
	_mood_badge_label.text = _mood_label_text
	_mood_badge_label.add_theme_color_override("font_color", _mood_badge_color)

	# Performance Macros & Loop Recorder
	_set_pill_active(_riser_btn, _synth.macro_riser, amber_sb)
	_set_pill_active(_drop_btn, _synth.macro_drop, magenta_sb)
	_set_pill_active(_space_btn, _synth.macro_space, violet_sb)
	_set_pill_active(_loop_rec_btn, _looper.recording, red_sb)
	_loop_play_btn.visible = _looper.has_loop_data()
	_loop_clr_btn.visible = _looper.has_loop_data()
	_set_pill_active(_loop_play_btn, _looper.playing_loop, lime_sb)
	_loop_len_btn.text = "%dB" % _looper.bar_count

	# Synth Presets, Waveforms, Scales, Filters, Arp, Chord, Chord Prog, Spatial Reverb
	for i in range(_preset_buttons.size()):
		var p_col: Color = SynthPresets.PRESETS[i].get("accent", _accent_color)
		_set_pill_active(_preset_buttons[i], i == _active_preset_idx, _make_active_pill_style(p_col))
	var cur_rp: Dictionary = _synth.get_reverb_preset_data()
	var cur_rp_col: Color = cur_rp.get("accent", _accent_color)
	_set_pill_active(_reverb_toggle_btn, _synth.reverb_enabled, _make_active_pill_style(cur_rp_col))
	_reverb_toggle_btn.text = "3D REV ON" if _synth.reverb_enabled else "3D REV OFF"
	for i in range(_reverb_preset_buttons.size()):
		var rp_col: Color = SynthPresets.REVERB_PRESETS[i].get("accent", _accent_color)
		_set_pill_active(_reverb_preset_buttons[i], _synth.reverb_enabled and i == _synth.reverb_preset, _make_active_pill_style(rp_col))
	_space_preset_btn.text = str(cur_rp.get("name", "HALL")) if _synth.reverb_enabled else "REV OFF"
	_space_preset_btn.tooltip_text = "3D Spatial Reverb: %s (Tap to Cycle)" % (str(cur_rp.get("full_name", "Concert Hall")) if _synth.reverb_enabled else "Bypassed")
	_set_pill_active(_space_preset_btn, _synth.reverb_enabled, _make_active_pill_style(cur_rp_col))
	if _synth.reverb_enabled:
		_space_desc_label.text = "3D SPATIAL · %s" % str(cur_rp.get("subtitle", "CONCERT HALL"))
		_space_desc_label.add_theme_color_override("font_color", Color(cur_rp_col.r, cur_rp_col.g, cur_rp_col.b, 0.90))
	else:
		_space_desc_label.text = "3D SPATIAL · BYPASSED"
		_space_desc_label.add_theme_color_override("font_color", Color(0.58, 0.68, 0.82, 0.72))

	# Master Tempo-Synced Stereo Delay Module state
	_set_pill_active(_delay_toggle_btn, _synth.echo_enabled, violet_sb)
	for i in range(_delay_sync_buttons.size()):
		_set_pill_active(_delay_sync_buttons[i], i == _synth.delay_sync_mode, active_sb if _synth.echo_enabled else violet_sb)
	_set_pill_active(_delay_ping_pong_btn, _synth.delay_ping_pong, magenta_sb)
	_delay_ping_pong_btn.text = "P-PONG" if _synth.delay_ping_pong else "STEREO"

	for i in range(_wave_buttons.size()):
		_set_pill_active(_wave_buttons[i], i == _synth.waveform, active_sb)
	var cur_key_i := posmod(_synth.root_semitone, 12)
	var cur_scale_i := clampi(_synth.scale_mode, 0, SynthPresets.SCALE_NAMES.size() - 1)
	if _key_option != null and _key_option.selected != cur_key_i:
		_key_option.select(cur_key_i)
	if _scale_option != null and _scale_option.selected != cur_scale_i:
		_scale_option.select(cur_scale_i)
	if _arp_key_option != null and _arp_key_option.selected != cur_key_i:
		_arp_key_option.select(cur_key_i)
	if _arp_scale_option != null and _arp_scale_option.selected != cur_scale_i:
		_arp_scale_option.select(cur_scale_i)
	_scale_box.modulate.a = 0.42 if _playfield.theremin_mode else 1.0
	_set_pill_active(_ai_bridge_btn, _llm_modal != null and _llm_modal.visible, harp_sb)
	for i in range(_filter_buttons.size()):
		var mode_id := int(_filter_buttons[i].get_meta("filter_mode", i))
		_set_pill_active(_filter_buttons[i], mode_id == _synth.filter_mode, active_sb)
	for i in range(_arp_mode_buttons.size()):
		var arp_sb := harp_sb if i == SynthPresets.ArpMode.GENERATIVE else (theremin_sb if (i == SynthPresets.ArpMode.CONVERGENT or i == SynthPresets.ArpMode.DIVERGENT) else (amber_sb if i == SynthPresets.ArpMode.ORDER else violet_sb))
		_set_pill_active(_arp_mode_buttons[i], i == _synth.arp_mode, arp_sb)
	for i in range(_arp_rate_buttons.size()):
		_set_pill_active(_arp_rate_buttons[i], i == _synth.arp_rate, active_sb)
	for i in range(_arp_oct_buttons.size()):
		_set_pill_active(_arp_oct_buttons[i], (i + 1) == _synth.arp_octaves, active_sb)
	var latch_holding := _synth.has_arp_latch_voices()
	_arp_latch_btn.text = "LATCH ON" if _synth.arp_latch else "LATCH"
	_set_pill_active(_arp_latch_btn, _synth.arp_latch, harp_sb if latch_holding else amber_sb)
	_arp_len_btn.text = "%dS" % _synth.arp_rhythm_length
	_set_pill_active(_arp_len_btn, _synth.arp_rhythm_length >= 16, active_sb)
	_arp_rhythm_preset_btn.text = _synth.get_arp_rhythm_preset_name()
	_set_pill_active(_arp_rhythm_preset_btn, _synth.arp_enabled, violet_sb)
	_arp_rhythm_grid.set_pattern(_synth.arp_rhythm_steps, _synth.arp_rhythm_length, _accent_color)
	for i in range(_chord_buttons.size()):
		_set_pill_active(_chord_buttons[i], i == _synth.chord_mode, magenta_sb)
	var smart_on := _synth.is_smart_chord_active()
	_set_pill_active(_smart_chord_btn, smart_on, harp_sb)
	_smart_chord_btn.text = "1-TOUCH ON" if smart_on else "1-TOUCH"
	for i in range(_chord_prog_buttons.size()):
		var is_sel := (i == _synth.chord_prog_index and smart_on) or (i == 0 and not smart_on)
		_set_pill_active(_chord_prog_buttons[i], is_sel, magenta_sb if i > 0 else active_sb)
	_prog_step_mode_btn.text = "SYNC: TOUCH" if _synth.prog_step_mode == 1 else "SYNC: BAR"
	_set_pill_active(_prog_step_mode_btn, smart_on and _synth.prog_step_mode == 1, theremin_sb)
	_set_pill_active(_prog_gen_btn, smart_on, amber_sb)

	# BPM-Locked Chord Memory Strip state
	if _cm_enable_btn != null and _chord_mem != null:
		_cm_enable_btn.text = "CHORD MEM ON" if _chord_mem.enabled else "CHORD MEM"
		_set_pill_active(_cm_enable_btn, _chord_mem.enabled, harp_sb)
		_cm_learn_btn.text = "● LEARN..." if _chord_mem.learn_armed else "LEARN"
		_set_pill_active(_cm_learn_btn, _chord_mem.learn_armed, amber_sb)
		_cm_auto_btn.text = "● AUTO" if _chord_mem.auto_cycle else "AUTO"
		_set_pill_active(_cm_auto_btn, _chord_mem.auto_cycle, lime_sb)
		_cm_quant_btn.text = "Q:%s" % ChordMemoryEngine.QUANTIZE_NAMES[clampi(_chord_mem.quantize_mode, 0, ChordMemoryEngine.QUANTIZE_NAMES.size() - 1)]
		_set_pill_active(_cm_quant_btn, _chord_mem.quantize_mode != ChordMemoryEngine.QuantizeMode.FREE, active_sb)
		_set_pill_active(_cm_vl_btn, _chord_mem.voice_leading, theremin_sb)
		_set_pill_active(_cm_bass_btn, _chord_mem.bass_double, violet_sb)
		_cm_inv_btn.text = "INV:%d" % _chord_mem.global_inversion
		_set_pill_active(_cm_inv_btn, _chord_mem.global_inversion > 0, magenta_sb)
		_cm_strum_btn.text = "STR:%dms" % int(round(_chord_mem.strum_ms))
		_set_pill_active(_cm_strum_btn, _chord_mem.strum_ms > 1.0, active_sb)
		if _cm_bank_option != null and _cm_bank_option.selected != _chord_mem.bank_index:
			_cm_bank_option.select(_chord_mem.bank_index)
		for si in range(_cm_slot_buttons.size()):
			var sb_btn := _cm_slot_buttons[si]
			sb_btn.text = "%d:%s" % [si + 1, _chord_mem.get_slot_display_label(si)]
			var is_act := (si == _chord_mem.active_slot)
			var is_q := (si == _chord_mem.queued_slot)
			var is_sel_slot := (si == _chord_mem.selected_slot)
			var slot_sb := harp_sb if is_act else (amber_sb if is_q else active_sb)
			_set_pill_active(sb_btn, is_act or is_q or is_sel_slot, slot_sb)

	if _mic_track_btn != null:
		_mic_track_btn.text = "TRACK" if _mic.auto_track else "LOCK"
		_set_pill_active(_mic_track_btn, _mic.auto_track, harp_sb)
	if _mic_apply_btn != null:
		_set_pill_active(_mic_apply_btn, _mic.detected_bpm > 0.0 or _mic.detected_root >= 0, active_sb)

	# Beat Patterns, Kit, Fill & Roll buttons
	for i in range(_beat_pattern_buttons.size()):
		var pat_c: Color = BeatPresets.PATTERNS[i].get("accent", beat_col)
		_set_pill_active(_beat_pattern_buttons[i], i == _beat.pattern_index, _make_active_pill_style(pat_c))
	if _beat_kit_option.selected != _beat.kit_index and _beat.kit_index >= 0 and _beat.kit_index < _beat_kit_option.item_count:
		_beat_kit_option.select(_beat.kit_index)
	_set_pill_active(_beat_fill_btn, _beat.fill_active, amber_sb)
	_set_pill_active(_roll_8_btn, _beat.roll_mode == 1, amber_sb)
	_set_pill_active(_roll_16_btn, _beat.roll_mode == 2, magenta_sb)
	_set_pill_active(_roll_32_btn, _beat.roll_mode == 3, red_sb)

	# Visual Step Sequencer Rack buttons
	_set_pill_active(_seq_play_btn, _step_seq.playing, lime_sb)
	_seq_play_btn.text = "STOP SEQ" if _step_seq.playing else "PLAY SEQ"
	_set_pill_active(_seq_rec_btn, _step_seq.recording, red_sb)
	_seq_rec_btn.text = "● OVERDUB" if _step_seq.recording else "OVERDUB REC"
	_seq_len_btn.text = "%d BAR" % _step_seq.bar_count if _step_seq.bar_count == 1 else "%d BARS" % _step_seq.bar_count
	_set_pill_active(_seq_synth_mute_btn, not _step_seq.synth_muted, active_sb)
	_seq_synth_mute_btn.text = "MELODY OFF" if _step_seq.synth_muted else "MELODY ON"
	_set_pill_active(_seq_beat_mute_btn, not _step_seq.beat_muted, magenta_sb)
	_seq_beat_mute_btn.text = "BEATS OFF" if _step_seq.beat_muted else "BEATS ON"
	for i in range(_seq_rate_buttons.size()):
		_set_pill_active(_seq_rate_buttons[i], i == _step_seq.clock_div, active_sb)
	_seq_midi_mode_btn.text = _step_seq.get_midi_seq_mode_label()
	_set_pill_active(_seq_midi_mode_btn, _step_seq.midi_seq_mode != StepSequencer.MidiSeqMode.RECORD_ONLY, harp_sb if _step_seq.midi_seq_mode == StepSequencer.MidiSeqMode.TRIGGER_TRANSPOSE else theremin_sb)
	var has_seq := _step_seq.has_any_data()
	var has_live_stems := _stem_exporter.has_live_audio()
	_set_pill_active(_seq_export_midi_btn, has_seq or _seq_export_flash_timer > 0.0, harp_sb)
	_set_pill_active(_seq_export_stems_btn, has_seq or has_live_stems or (_stem_modal != null and _stem_modal.visible), violet_sb)
	if _seq_export_flash_timer > 0.0:
		_seq_export_midi_btn.text = _seq_export_flash_text
	else:
		_seq_export_midi_btn.text = "EXPORT .MID"
		if has_seq:
			_seq_export_midi_btn.tooltip_text = "Export %d-Bar Step Sequencer Loop (Ch 1 Melody + Ch 10 Drums) as .mid" % _step_seq.bar_count
		else:
			_seq_export_midi_btn.tooltip_text = "Paint steps or press GROOVE, then click to export a standard .mid loop"
	_seq_undo_btn.disabled = not _step_seq.can_undo()

	# Global Toggles
	_set_pill_active(_harp_btn, _playfield.harp_mode, harp_sb)
	_set_pill_active(_theremin_btn, _playfield.theremin_mode, theremin_sb)
	_air_cam_btn.visible = _playfield.theremin_mode
	var air_sb := harp_sb if _air_theremin.is_live_camera() else (amber_sb if _air_theremin.using_fallback else theremin_sb)
	_set_pill_active(_air_cam_btn, _air_theremin.enabled, air_sb)
	if not _air_theremin.enabled:
		_air_cam_btn.text = "AIR CAM"
	elif _air_theremin.is_live_camera():
		_air_cam_btn.text = "● AIR"
	elif _air_theremin.using_fallback:
		_air_cam_btn.text = "AIR FB"
	else:
		_air_cam_btn.text = "CAM..."
	_set_pill_active(_xy_pad_btn, _xy_pad_mode, magenta_sb)
	var is_pm := (_xy_playfield.pad_mode == XyPerformancePad.PadMode.PRESET_MORPH)
	_set_pill_active(_xy_mode_axes_btn, not is_pm, active_sb)
	_set_pill_active(_xy_mode_morph_btn, is_pm, magenta_sb)
	_x_axis_lbl.visible = not is_pm
	_x_axis_option.visible = not is_pm
	_x_val_label.visible = not is_pm
	_swap_axes_btn.visible = not is_pm
	_y_axis_lbl.visible = not is_pm
	_y_axis_option.visible = not is_pm
	_y_val_label.visible = not is_pm
	_morph_a_lbl.visible = is_pm
	_morph_a_option.visible = is_pm
	_morph_swap_btn.visible = is_pm
	_morph_b_lbl.visible = is_pm
	_morph_b_option.visible = is_pm
	_morph_pct_label.visible = is_pm
	_morph_y_lbl.visible = is_pm
	_morph_y_option.visible = is_pm
	_morph_audition_btn.visible = is_pm
	var aud_on := _synth.is_morph_audition_active()
	_set_pill_active(_morph_audition_btn, aud_on, lime_sb)
	_morph_audition_btn.text = "● PLAY" if aud_on else "AUDITION"
	_set_pill_active(_xy_latch_btn, _xy_playfield.latch_enabled, amber_sb)
	_xy_latch_btn.text = "HOLD ON" if _xy_playfield.latch_enabled else "LATCH"
	_xy_clear_btn.text = "CENTER" if is_pm else "CLEAR"
	var x_idx := _x_axis_option.get_item_index(_xy_playfield.x_param)
	if x_idx >= 0 and _x_axis_option.selected != x_idx:
		_x_axis_option.select(x_idx)
	var y_idx := _y_axis_option.get_item_index(_xy_playfield.y_param)
	if y_idx >= 0 and _y_axis_option.selected != y_idx:
		_y_axis_option.select(y_idx)
	var my_idx := _morph_y_option.get_item_index(_xy_playfield.morph_y_target)
	if my_idx >= 0 and _morph_y_option.selected != my_idx:
		_morph_y_option.select(my_idx)
	if _morph_a_option.item_count > _morph_a_idx and _morph_a_option.selected != _morph_a_idx:
		_morph_a_option.select(_morph_a_idx)
	if _morph_b_option.item_count > _morph_b_idx and _morph_b_option.selected != _morph_b_idx:
		_morph_b_option.select(_morph_b_idx)
	_set_pill_active(_beat_btn, _beat.playing, lime_sb)
	_set_pill_active(_beat_play_btn, _beat.playing, lime_sb)
	_beat_play_btn.text = "STOP BEAT" if _beat.playing else "PLAY BEAT"
	_set_pill_active(_arp_btn, _synth.arp_enabled, harp_sb if _synth.arp_mode == SynthPresets.ArpMode.GENERATIVE else violet_sb)
	_set_pill_active(_echo_btn, _synth.echo_enabled, violet_sb)
	_set_pill_active(_drone_btn, _synth.drone_hold, magenta_sb)
	_set_pill_active(_hover_btn, _playfield.hover_play_enabled, active_sb)
	_set_pill_active(_gyro_btn, _gyro.enabled, active_sb)
	var mic_sb := harp_sb if _mic.is_locked() else (amber_sb if _mic.status == MicAudioAnalyzer.Status.REQUESTING else theremin_sb)
	_set_pill_active(_mic_btn, _mic.enabled, mic_sb)
	if not _mic.enabled:
		_mic_btn.text = "MIC"
		_mic_btn.tooltip_text = "Toggle Live Microphone Sync (Auto-Detect Key, Scale & BPM)"
	elif _mic.status == MicAudioAnalyzer.Status.REQUESTING:
		_mic_btn.text = "MIC..."
		_mic_btn.tooltip_text = "Requesting Microphone Permission..."
	else:
		_mic_btn.text = "● MIC"
		_mic_btn.tooltip_text = "Live Mic Sync Active (%s) · Click to Stop" % _mic.get_lock_badge_text()
	_last_mic_btn_txt = _mic_btn.text
	if _mic_status_pill != null:
		_mic_status_pill.visible = _mic.enabled
		if _mic.enabled and _mic_status_lbl != null:
			var badge_txt := _mic.get_lock_badge_text()
			_mic_status_lbl.text = badge_txt
			_last_mic_badge_txt = badge_txt
	var midi_conn := _midi_in.is_connected_any()
	var midi_open := _midi_panel != null and _midi_panel.is_open()
	var midi_flash := _midi_in.activity_flash > 0.08
	var midi_sb := harp_sb if (midi_conn or midi_flash) else theremin_sb
	if midi_flash:
		midi_sb = _make_active_pill_style(Color(0.32, 1.0, 0.84))
	_set_pill_active(_midi_in_btn, midi_conn or midi_open or midi_flash, midi_sb)
	if midi_conn:
		var dc := _midi_in.get_device_count()
		_midi_in_btn.text = "● MIDI" if dc == 1 else "● MIDI (%d)" % dc
		_midi_in_btn.tooltip_text = "MIDI Connected (%s) · Click to Configure (F7)" % _midi_in.get_selected_device_name()
	else:
		_midi_in_btn.text = "MIDI IN"
		_midi_in_btn.tooltip_text = "External Hardware MIDI Input (%s) · Click to Configure (F7)" % _midi_in.get_status_badge_text()
	_ui_size_btn.text = UI_SIZE_LABELS[clampi(_ui_size_tier, 0, UI_SIZE_LABELS.size() - 1)]
	_set_pill_active(_ui_size_btn, _ui_size_tier > 0, theremin_sb)
	_set_pill_active(_vinyl_btn, _synth.vinyl_enabled, amber_sb)
	_set_pill_active(_gyro_warp_btn, _gyro.enabled and _gyro_fx_warp, amber_sb)
	_set_pill_active(_sidechain_btn, _synth.sidechain_enabled, _make_active_pill_style(Color(1.0, 0.30, 0.56)))
	var cur_sc_p: Dictionary = SynthPresets.SIDECHAIN_PRESETS[clampi(_sc_preset_idx, 0, SynthPresets.SIDECHAIN_PRESETS.size() - 1)]
	_sc_preset_btn.text = str(cur_sc_p["name"])
	_set_pill_active(_spatial_auto_btn, _spatial_auto_pan, magenta_sb)
	var cur_sp_p: Dictionary = SynthPresets.SPATIAL_PRESETS[clampi(_spatial_preset_idx, 0, SynthPresets.SPATIAL_PRESETS.size() - 1)]
	_spatial_preset_btn.text = str(cur_sp_p["name"])
	_set_pill_active(_bus_comp_toggle_btn, _master_comp_enabled, theremin_sb)
	_bus_comp_toggle_btn.text = "COMP ON" if _master_comp_enabled else "COMP OFF"
	_set_pill_active(_limiter_toggle_btn, _master_limiter_enabled, harp_sb)
	_limiter_toggle_btn.text = "LIMITER ON" if _master_limiter_enabled else "LIMITER OFF"
	_set_pill_active(_res_sweep_toggle_btn, _synth.res_sweep_enabled, harp_sb)
	_res_sweep_toggle_btn.text = "SWEEP ON" if _synth.res_sweep_enabled else "SWEEP OFF"

	# MIDI Session Recorder & Export controls
	_set_pill_active(_midi_rec_btn, _midi_rec.recording, red_sb)
	if _midi_rec.recording:
		var secs := int(floor(_midi_rec.elapsed_seconds))
		_midi_rec_btn.text = "● %d:%02d" % [secs / 60, secs % 60]
		_midi_rec_btn.tooltip_text = "Stop MIDI Recording (%s) · Shortcut: F9 / Ctrl+R" % _midi_rec.get_status_summary()
	else:
		_midi_rec_btn.text = "MIDI REC"
		_midi_rec_btn.tooltip_text = "Start / Stop Live Multi-Track MIDI Recording (Synth Ch 1 + Drums Ch 10 + Pitch Bend & CC) · F9 / Ctrl+R"

	var has_midi := _midi_rec.has_midi_data()
	var midi_ev_total := _midi_rec.get_total_event_count()
	_set_pill_active(_midi_export_btn, has_midi or has_seq or _midi_export_flash_timer > 0.0, harp_sb)
	if _midi_export_flash_timer > 0.0:
		_midi_export_btn.text = _midi_export_flash_text
	elif has_midi:
		_midi_export_btn.text = "SAVE .MID (%d)" % midi_ev_total if midi_ev_total < 1000 else "SAVE .MID"
		_midi_export_btn.tooltip_text = "Export Live Performance (.mid — %s) · F10 / Ctrl+E" % _midi_rec.get_status_summary()
	elif has_seq:
		_midi_export_btn.text = "SEQ .MID"
		_midi_export_btn.tooltip_text = "Export %d-Bar Step Sequencer Loop (.mid) — or press MIDI REC for live performance · F10 / Ctrl+E" % _step_seq.bar_count
	else:
		_midi_export_btn.text = "EXPORT"
		_midi_export_btn.tooltip_text = "Press MIDI REC to capture live play, or program a loop in SEQ tab to export .mid · F10 / Ctrl+E"

	_set_pill_active(_stem_export_btn, has_live_stems or has_seq or (_stem_modal != null and _stem_modal.visible), violet_sb)
	if has_live_stems:
		_stem_export_btn.tooltip_text = "Export Captured Live WAV Stems (Lead, Bass, Drums, Pads) + MIDI"
	elif has_seq:
		_stem_export_btn.tooltip_text = "Render %d-Bar SEQ Loop as Separate WAV Stems (Lead, Bass, Drums, Pads) + MIDI" % _step_seq.bar_count
	else:
		_stem_export_btn.tooltip_text = "Open Multitrack WAV Stem Exporter (Lead, Bass, Drums, Pads) · Record Live or Program SEQ"

	var oct_prefix := "+" if _synth.octave > 0 else ""
	_oct_val_label.text = "%s%d" % [oct_prefix, _synth.octave]
	_top_bpm_label.text = "%d BPM" % int(round(_beat.bpm))

	_sync_all_sliders()
	_sync_master_spatial()
	_sync_master_output()
	_title_label.add_theme_color_override("font_color", _accent_color if _active_tab != ActiveTab.BEAT_PAD else beat_col)


func _sync_all_sliders() -> void:
	_set_slider_val("arp_gate", _synth.arp_gate_length, "%d%%" % int(round(_synth.arp_gate_length * 100.0)))
	_set_slider_val("arp_swing", _synth.arp_swing, "%d%%" % int(round(_synth.arp_swing * 100.0)))
	_set_slider_val("seq_gate", _step_seq.gate_length, "%d%%" % int(round(_step_seq.gate_length * 100.0)))
	_set_slider_val("seq_swing", _step_seq.swing, "%d%%" % int(round(_step_seq.swing * 100.0)))
	_set_slider_val("sub", _synth.sub_level, "%d%%" % int(round(_synth.sub_level * 100.0)))
	_set_slider_val("detune", _synth.detune, "%d%%" % int(round(_synth.detune * 100.0)))
	_set_slider_val("cutoff", _synth.filter_cutoff, "%d%%" % int(round(_synth.filter_cutoff * 100.0)))
	_set_slider_val("res", _synth.filter_res, "%d%%" % int(round(_synth.filter_res * 100.0)))
	_set_slider_val("fenv", _synth.filter_env_amt, "%d%%" % int(round(_synth.filter_env_amt * 100.0)))
	_set_slider_val("glide", _synth.glide_amount, "%d%%" % int(round(_synth.glide_amount * 100.0)))
	_set_slider_val("atk", _synth.env_attack, "%dms" % int(round(_synth.env_attack * 1000.0)))
	_set_slider_val("rel", _synth.env_release, "%dms" % int(round(_synth.env_release * 1000.0)))

	# Dual-LFO Matrix sliders
	var lfo_div_max := float(maxi(SynthEngine.LFO_SYNC_NAMES.size() - 1, 1))
	if _synth.lfo1_sync:
		var d1 := clampi(_synth.lfo1_sync_div, 0, SynthEngine.LFO_SYNC_NAMES.size() - 1)
		_set_slider_val("lfo1_rate", float(d1) / lfo_div_max, SynthEngine.LFO_SYNC_NAMES[d1])
	else:
		_set_slider_val("lfo1_rate", _lfo_hz_to_norm(_synth.lfo1_rate_hz), "%.1fHz" % _synth.lfo1_rate_hz)
	_set_slider_val("lfo1_cut", _synth.lfo1_to_cutoff, "%d%%" % int(round(_synth.lfo1_to_cutoff * 100.0)))
	_set_slider_val("lfo1_pitch", _synth.lfo1_to_pitch, "%d%%" % int(round(_synth.lfo1_to_pitch * 100.0)))
	_set_slider_val("lfo1_pan", _synth.lfo1_to_pan, "%d%%" % int(round(_synth.lfo1_to_pan * 100.0)))

	if _synth.lfo2_sync:
		var d2 := clampi(_synth.lfo2_sync_div, 0, SynthEngine.LFO_SYNC_NAMES.size() - 1)
		_set_slider_val("lfo2_rate", float(d2) / lfo_div_max, SynthEngine.LFO_SYNC_NAMES[d2])
	else:
		_set_slider_val("lfo2_rate", _lfo_hz_to_norm(_synth.lfo2_rate_hz), "%.1fHz" % _synth.lfo2_rate_hz)
	_set_slider_val("lfo2_cut", _synth.lfo2_to_cutoff, "%d%%" % int(round(_synth.lfo2_to_cutoff * 100.0)))
	_set_slider_val("lfo2_pitch", _synth.lfo2_to_pitch, "%d%%" % int(round(_synth.lfo2_to_pitch * 100.0)))
	_set_slider_val("lfo2_pan", _synth.lfo2_to_pan, "%d%%" % int(round(_synth.lfo2_to_pan * 100.0)))

	_set_slider_val("drive", _synth.overdrive, "%d%%" % int(round(_synth.overdrive * 100.0)))
	_set_slider_val("crush", _synth.bitcrush, "%d%%" % int(round(_synth.bitcrush * 100.0)))
	_set_slider_val("warmth", _synth.vinyl_warmth, "%d%%" % int(round(_synth.vinyl_warmth * 100.0)))
	_set_slider_val("crackle", _synth.vinyl_crackle, "%d%%" % int(round(_synth.vinyl_crackle * 100.0)))
	_set_slider_val("chorus", _synth.chorus_mix, "%d%%" % int(round(_synth.chorus_mix * 100.0)))
	_set_slider_val("rev_room", _synth.reverb_room_size, "%d%%" % int(round(_synth.reverb_room_size * 100.0)))
	_set_slider_val("rev_damp", _synth.reverb_damping, "%d%%" % int(round(_synth.reverb_damping * 100.0)))
	_set_slider_val("rev_width", _synth.reverb_stereo_width, "%d%%" % int(round(_synth.reverb_stereo_width * 100.0)))
	_set_slider_val("reverb", _synth.reverb_mix, "%d%%" % int(round(_synth.reverb_mix * 100.0)))
	_set_slider_val("echo", _synth.echo_mix, "%d%%" % int(round(_synth.echo_mix * 100.0)))
	_set_slider_val("fdbk", _synth.echo_feedback, "%d%%" % int(round(_synth.echo_feedback * 100.0)))
	_set_slider_val("damp", _synth.delay_damping, "%d%%" % int(round(_synth.delay_damping * 100.0)))
	var eff_ms := int(round(_synth.get_effective_delay_seconds() * 1000.0))
	var time_str := "%dms" % eff_ms if _synth.delay_sync_mode == SynthEngine.DelaySyncMode.FREE else "%s·%dms" % [SynthEngine.DELAY_SYNC_NAMES[_synth.delay_sync_mode], eff_ms]
	_set_slider_val("dtime", _synth.get_effective_delay_seconds(), time_str)
	_set_slider_val("wobble", _synth.lfo_depth, "%d%%" % int(round(_synth.lfo_depth * 100.0)))
	_set_slider_val("gsens", _gyro.sensitivity, "%.1fx" % _gyro.sensitivity)
	_set_slider_val("sc_depth", _synth.sidechain_depth, "%d%%" % int(round(_synth.sidechain_depth * 100.0)))
	_set_slider_val("sc_rel", _synth.sidechain_release, "%dms" % int(round(_synth.sidechain_release * 1000.0)))
	_set_slider_val("width", _stereo_width, "%d%%" % int(round(_stereo_width * 100.0)))
	var sw_hz := clampf(_synth.res_sweep_rate, 0.08, 8.0)
	_set_slider_val("res_sweep_rate", _res_sweep_hz_to_norm(sw_hz), "%.2fHz" % sw_hz if sw_hz < 1.0 else "%.1fHz" % sw_hz)
	_set_slider_val("res_sweep_depth", _synth.res_sweep_depth, "%d%%" % int(round(_synth.res_sweep_depth * 100.0)))
	_set_slider_val("comp_thresh", _master_comp_threshold_db, "%.1fdB" % _master_comp_threshold_db)
	_set_slider_val("comp_ratio", _master_comp_ratio, "%.1f:1" % _master_comp_ratio)
	_set_slider_val("comp_attack", _master_comp_attack_ms, "%.1fms" % _master_comp_attack_ms)
	_set_slider_val("comp_release", _master_comp_release_ms, "%dms" % int(round(_master_comp_release_ms)))
	_set_slider_val("comp_makeup", _master_comp_makeup_db, "%+.1fdB" % _master_comp_makeup_db)
	_set_slider_val("tube_drive", _master_tube_drive, "%d%%" % int(round(_master_tube_drive * 100.0)))
	_set_slider_val("in_gain", _master_input_gain_db, "%+.1fdB" % _master_input_gain_db)
	_set_slider_val("ceiling", _master_ceiling_db, "%.1fdB" % _master_ceiling_db)

	_set_slider_val("bpm", _beat.bpm, "%d" % int(round(_beat.bpm)))
	_top_bpm_label.text = "%d BPM" % int(round(_beat.bpm))
	_set_slider_val("swing", _beat.swing, "%d%%" % int(round(_beat.swing * 100.0)))
	_set_slider_val("human", _beat.humanize, "%d%%" % int(round(_beat.humanize * 100.0)))
	_set_slider_val("kpitch", _beat.kit_pitch, "%+.1fst" % _beat.kit_pitch)
	_set_slider_val("kdecay", _beat.kit_decay, "%d%%" % int(round(_beat.kit_decay * 100.0)))
	_set_slider_val("bvol", _beat.master_volume, "%d%%" % int(round(_beat.master_volume * 100.0)))


func _set_pill_active(btn: Button, is_active: bool, active_sb: StyleBoxFlat) -> void:
	if btn == null:
		return
	if is_active:
		btn.add_theme_stylebox_override("normal", active_sb)
		btn.add_theme_stylebox_override("hover", active_sb)
		btn.add_theme_color_override("font_color", Color(0.03, 0.05, 0.09))
		btn.add_theme_color_override("font_hover_color", Color(0.03, 0.05, 0.09))
	else:
		btn.remove_theme_stylebox_override("normal")
		btn.remove_theme_stylebox_override("hover")
		btn.remove_theme_color_override("font_color")
		btn.remove_theme_color_override("font_hover_color")


func _play_click() -> void:
	_synth.ensure_audio_started()
	_beat.ensure_audio_started()
	if _click_sfx != null:
		_click_sfx.play()


func _play_preset_chime() -> void:
	_synth.ensure_audio_started()
	_beat.ensure_audio_started()
	if _preset_sfx != null:
		_preset_sfx.play()


func _show_status_toast(msg: String, duration: float = 2.4, tint: Color = Color(0.75, 0.92, 1.0, 0.92)) -> void:
	if _hint_label == null:
		return
	_hint_label.text = msg
	_hint_label.add_theme_color_override("font_color", tint)
	_hint_alpha = 1.0
	_hint_fading = false
	_toast_timer = maxf(duration, 0.4)
	_hint_label.visible = true
	_hint_label.modulate.a = 1.0


func _handle_midi_rec_toggle() -> void:
	_play_click()
	_midi_rec.toggle_record()
	if _midi_rec.recording:
		_stem_exporter.start_live_capture()
		_show_status_toast("● LIVE REC ACTIVE  ·  CAPTURING MIDI + 4 AUDIO STEMS (LEAD, BASS, DRUMS, PADS)", 2.8, Color(1.0, 0.42, 0.52, 0.96))
	else:
		_stem_exporter.stop_live_capture()
		if _midi_rec.has_midi_data() or _stem_exporter.has_live_audio():
			_show_status_toast("CAPTURED: %s  ·  CLICK SAVE .MID OR STEMS TO EXPORT" % _midi_rec.get_status_summary(), 3.0, Color(0.24, 1.0, 0.78, 0.95))
		else:
			_show_status_toast("RECORDING STOPPED  ·  NO NOTES OR AUDIO CAPTURED", 1.8, Color(0.75, 0.88, 1.0, 0.88))
	_refresh_ui_state()


func _open_stem_modal(preferred_source: String = "live") -> void:
	_play_click()
	if _stem_modal == null:
		return
	if _midi_rec.recording:
		_midi_rec.stop_recording()
	if _stem_exporter.capturing:
		_stem_exporter.stop_live_capture()
	var peaks := {
		"lead": _stem_exporter.peak_lead,
		"bass": _stem_exporter.peak_bass,
		"drums": _stem_exporter.peak_drums,
		"pads": _stem_exporter.peak_pads,
	}
	_stem_modal.open_modal(
		preferred_source,
		_stem_exporter.has_live_audio(),
		_stem_exporter.get_live_duration_seconds(),
		_step_seq.has_any_data(),
		_step_seq.bar_count,
		int(round(_beat.bpm)),
		peaks,
		_accent_color
	)
	_refresh_ui_state()


func _on_stem_export_requested(source_mode: String, stem_ids: Array[String], bit_depth: int, include_midi: bool) -> void:
	var res: Dictionary = await _stem_exporter.export_stems_async(
		source_mode,
		stem_ids,
		bit_depth,
		include_midi,
		_step_seq,
		_midi_rec
	)
	if bool(res.get("ok", false)):
		_play_preset_chime()
		var wav_cnt := int(res.get("wav_count", 0))
		var midi_ok := bool(res.get("midi_exported", false))
		var kb := int(round(float(int(res.get("total_bytes", 0))) / 1024.0))
		var suffix := " + MIDI" if midi_ok else ""
		var msg := "EXPORTED %d WAV STEM%s%s (48kHz %d-BIT · %d KB)" % [
			wav_cnt,
			"S" if wav_cnt != 1 else "",
			suffix,
			bit_depth,
			kb,
		]
		var stem_paths: Array = res.get("paths", [])
		if not stem_paths.is_empty():
			msg += _export_location_suffix(str(stem_paths[0]))
		if _stem_modal != null:
			_stem_modal.show_export_result(true, msg)
		_show_status_toast(msg, 3.6, Color(0.20, 1.0, 0.76, 0.96))
	else:
		_play_click()
		var err_msg := str(res.get("message", "EXPORT FAILED"))
		if _stem_modal != null:
			_stem_modal.show_export_result(false, "Export failed: %s" % err_msg)
		_show_status_toast("STEM EXPORT: %s" % err_msg, 2.4, Color(1.0, 0.72, 0.30, 0.95))
	_refresh_ui_state()


## " -> Download/Syntholiloquy/..." on platforms that save to disk; "" on web,
## where the browser download bar already shows the file.
func _export_location_suffix(path: String) -> String:
	if OS.has_feature("web") or path.is_empty():
		return ""
	return "  →  %s" % ExportSink.describe_location({"path": path})


func _handle_midi_export() -> void:
	var res: Dictionary
	if _midi_rec.has_midi_data() or _midi_rec.recording:
		res = _midi_rec.export_midi()
	elif _step_seq.has_any_data():
		res = _midi_rec.export_step_sequencer(_step_seq)
	else:
		res = {"ok": false, "message": "NO NOTES"}

	if bool(res.get("ok", false)):
		_play_preset_chime()
		_midi_export_flash_text = "SAVED .MID!"
		_midi_export_flash_timer = 2.2
		var n_cnt := int(res.get("notes", 0))
		var d_cnt := int(res.get("drums", 0))
		var cc_cnt := int(res.get("cc", 0))
		var fname := str(res.get("filename", "")) + _export_location_suffix(str(res.get("path", "")))
		if str(res.get("kind", "live")) == "seq":
			_midi_export_btn.tooltip_text = "Exported SEQ Loop: %s (%d synth, %d drums)" % [fname, n_cnt, d_cnt]
			_show_status_toast("EXPORTED %s  ·  %d NOTES · %d DRUMS" % [fname, n_cnt, d_cnt], 3.0, Color(0.20, 1.0, 0.76, 0.96))
		else:
			_midi_export_btn.tooltip_text = "Exported Live MIDI: %s (%d synth, %d drums, %d CC/bend)" % [fname, n_cnt, d_cnt, cc_cnt]
			_show_status_toast("EXPORTED %s  ·  %d NOTES · %d DRUMS · %d CC/BEND" % [fname, n_cnt, d_cnt, cc_cnt], 3.2, Color(0.20, 1.0, 0.76, 0.96))
	else:
		_play_click()
		_midi_export_flash_text = str(res.get("message", "NO NOTES"))
		_midi_export_flash_timer = 1.4
		_show_status_toast("PRESS MIDI REC (F9) TO RECORD LIVE, OR PAINT STEPS IN SEQ TAB", 2.4, Color(1.0, 0.74, 0.30, 0.94))
	_refresh_ui_state()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		_synth.ensure_audio_started()
		_beat.ensure_audio_started()

	# Keyboard drum triggers when on BEAT PAD tab (1-6 = Kick, Snare, Clap, Hat, Rim, Perc; Tab = switch view)
	if event is InputEventKey:
		# Typing into a text field (AI prompt, JSON editor, labels) is not playing.
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			return
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_F7:
				_play_click()
				if _midi_panel != null:
					_midi_panel.toggle_open()
				_refresh_ui_state()
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_F8:
				_play_click()
				if _tuner_panel != null:
					_tuner_panel.toggle_open()
					_tuner.set_panel_open(_tuner_panel.is_open())
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_F9 or (ke.ctrl_pressed and ke.keycode == KEY_R):
				_handle_midi_rec_toggle()
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_F10 or (ke.ctrl_pressed and ke.keycode == KEY_E):
				_handle_midi_export()
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_TAB:
				_play_click()
				_switch_tab((_active_tab + 1) % 4)
				get_viewport().set_input_as_handled()
				return
			if _active_tab == ActiveTab.LAUNCH_PADS and not _launch_playfield.edit_mode:
				var pad_k := _keycode_to_launch_pad(ke.keycode)
				if pad_k >= 0:
					_launch_engine.press_pad(pad_k)
					_launch_playfield.spawn_pad_ripple(pad_k, _launch_engine.get_pad_color(pad_k))
					get_viewport().set_input_as_handled()
					return
			if _active_tab == ActiveTab.BEAT_PAD:
				match ke.keycode:
					KEY_1, KEY_Z:
						_beat.trigger_drum("kick", 1.0)
						_beat_playfield.trigger_visual_hit("kick")
					KEY_2, KEY_X:
						_beat.trigger_drum("snare", 1.0)
						_beat_playfield.trigger_visual_hit("snare")
					KEY_3, KEY_C:
						_beat.trigger_drum("clap", 1.0)
						_beat_playfield.trigger_visual_hit("clap")
					KEY_4, KEY_V:
						_beat.trigger_drum("hat_c", 1.0)
						_beat_playfield.trigger_visual_hit("hat")
					KEY_5, KEY_B:
						_beat.trigger_drum("rim", 1.0)
						_beat_playfield.trigger_visual_hit("rim")
					KEY_6, KEY_N:
						_beat.trigger_drum("perc", 1.0)
						_beat_playfield.trigger_visual_hit("perc")
		elif not ke.pressed and _active_tab == ActiveTab.LAUNCH_PADS and not _launch_playfield.edit_mode:
			var pad_rel := _keycode_to_launch_pad(ke.keycode)
			if pad_rel >= 0:
				_launch_engine.release_pad(pad_rel)


func _keycode_to_launch_pad(keycode: Key) -> int:
	match keycode:
		KEY_1: return 0
		KEY_2: return 1
		KEY_3: return 2
		KEY_4: return 3
		KEY_Q: return 4
		KEY_W: return 5
		KEY_E: return 6
		KEY_R: return 7
		KEY_A: return 8
		KEY_S: return 9
		KEY_D: return 10
		KEY_F: return 11
		KEY_Z: return 12
		KEY_X: return 13
		KEY_C: return 14
		KEY_V: return 15
	return -1


func _process(delta: float) -> void:
	# Smooth generative emotional-tone parameter morphing
	if _mood_morph_active:
		_step_mood_morph(delta)

	# Smooth neon backdrop color theme tint transition
	if _bg_rect != null:
		_bg_rect.self_modulate = _bg_rect.self_modulate.lerp(_target_bg_tint, clampf(delta * 5.5, 0.0, 1.0))

	# Route GyroController + subtle Live Mic brightness -> SynthEngine & BeatEngine
	_synth.mod_pitch_bend = _gyro.tilt_x * 2.5
	var mic_flt_nudge := _mic.filter_brightness_offset if _mic.is_listening() else 0.0
	_synth.mod_filter_offset = clampf(_gyro.tilt_y * 0.42 + mic_flt_nudge, -0.5, 0.5)
	if _mic.enabled and _mic_target_bpm >= 60.0 and _focus_active_slider_key != "bpm":
		var bpm_diff := _mic_target_bpm - _beat.bpm
		if absf(bpm_diff) > 0.15:
			var next_bpm := lerpf(_beat.bpm, _mic_target_bpm, clampf(delta * 2.6, 0.0, 1.0))
			if absf(_mic_target_bpm - next_bpm) < 0.25:
				next_bpm = _mic_target_bpm
			var prev_round := int(round(_beat.bpm))
			_beat.set_bpm(next_bpm)
			var cur_round := int(round(_beat.bpm))
			if cur_round != prev_round:
				_set_slider_val("bpm", _beat.bpm, "%d" % cur_round)
				_top_bpm_label.text = "%d BPM" % cur_round
	_synth.mod_echo_offset = _gyro.tilt_y * 0.28
	if _gyro.enabled and _gyro_fx_warp:
		# Pitch axis (tilt_y) warps stereo delay feedback (-24%..+34%, safely capped at 84% in SynthEngine)
		_synth.mod_delay_fb_offset = _gyro.tilt_y * 0.34 if _gyro.tilt_y >= 0.0 else _gyro.tilt_y * 0.24
		# Roll axis (|tilt_x|) warps bitcrush distortion amount (0%..+68%, smoothly interpolated per sample)
		var roll_mag := maxf(absf(_gyro.tilt_x) - 0.06, 0.0) / 0.94
		_synth.mod_bitcrush_offset = roll_mag * 0.68
	else:
		_synth.mod_delay_fb_offset = 0.0
		_synth.mod_bitcrush_offset = 0.0
	_synth.mod_wobble_offset = _gyro.vibrato_amount * 0.28
	_synth.mod_vibrato = _gyro.vibrato_amount
	_synth.mod_tilt_x = _gyro.tilt_x
	_synth.mod_tilt_y = _gyro.tilt_y
	_beat.gyro_filter_offset = _gyro.tilt_y if _gyro.enabled else 0.0

	# Live Dual-LFO Oscilloscope Monitors
	if _page_lfo.visible:
		var act1 := maxf(maxf(_synth.lfo1_to_cutoff, _synth.lfo1_to_pitch), _synth.lfo1_to_pan)
		var act2 := maxf(maxf(_synth.lfo2_to_cutoff, _synth.lfo2_to_pitch), _synth.lfo2_to_pan)
		_lfo1_monitor.update_monitor(_synth.lfo1_waveform, _synth.lfo1_phase, _synth.lfo1_value, _synth.lfo1_enabled, act1, Color(0.10, 0.92, 1.0))
		_lfo2_monitor.update_monitor(_synth.lfo2_waveform, _synth.lfo2_phase, _synth.lfo2_value, _synth.lfo2_enabled, act2, Color(0.98, 0.28, 0.86))

	# Live Programmable Arpeggiator Rhythm Grid playhead
	if _page_arp.visible:
		_arp_rhythm_grid.update_playhead(_synth.arp_rhythm_step, _synth.arp_enabled and _synth.active_voice_count > 0)

	# Live Gyroscope Tilt FX Warp visual feedback on Delay Feedback & Bitcrush value readouts
	if _page_fx.visible:
		var fdbk_warped := _gyro.enabled and _gyro_fx_warp and absf(_synth.mod_delay_fb_offset) > 0.015
		var fdbk_txt := "%d%%→%d%%" % [int(round(_synth.echo_feedback * 100.0)), int(round(_synth.effective_delay_fb_live * 100.0))] if fdbk_warped else "%d%%" % int(round(_synth.echo_feedback * 100.0))
		if fdbk_txt != _last_fdbk_warp_txt:
			_last_fdbk_warp_txt = fdbk_txt
			_set_slider_text("fdbk", fdbk_txt)
			if _sliders.has("fdbk"):
				var flbl: Label = _sliders["fdbk"]["val"] as Label
				if fdbk_warped:
					flbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.20))
				else:
					flbl.remove_theme_color_override("font_color")

		var crush_warped := _gyro.enabled and _gyro_fx_warp and _synth.mod_bitcrush_offset > 0.015
		var crush_txt := "%d%%→%d%%" % [int(round(_synth.bitcrush * 100.0)), int(round(_synth.effective_bitcrush_live * 100.0))] if crush_warped else "%d%%" % int(round(_synth.bitcrush * 100.0))
		if crush_txt != _last_crush_warp_txt:
			_last_crush_warp_txt = crush_txt
			_set_slider_text("crush", crush_txt)
			if _sliders.has("crush"):
				var clbl: Label = _sliders["crush"]["val"] as Label
				if crush_warped:
					clbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.86))
				else:
					clbl.remove_theme_color_override("font_color")

	# Master 3D Spatial Auto-Pan Orbit (BPM-synced smooth 2-bar elliptical sweep)
	if _spatial_auto_pan:
		var orbit_hz := (_beat.bpm / 60.0) / 8.0
		_spatial_orbit_phase = fmod(_spatial_orbit_phase + delta * orbit_hz * TAU, TAU)
		_spatial_x = sin(_spatial_orbit_phase) * 0.86
		_spatial_z = cos(_spatial_orbit_phase * 0.5) * 0.62
		_sync_master_spatial()

	if _synth_rack.visible and _rack_expanded and _page_main.visible:
		_gyro_radar.update_telemetry(
			_gyro.tilt_x,
			_gyro.tilt_y,
			_gyro.vibrato_amount,
			_gyro.enabled,
			_accent_color,
			_gyro.has_hardware_sensor
		)

	# Real-time XY Performance Pad readouts (dirty-checked to avoid 60Hz text reshaping)
	if _xy_bar_panel.visible:
		var p_cnt := _xy_playfield.get_active_puck_count()
		var p_txt := "%d %s" % [p_cnt, "NODE" if p_cnt == 1 else "NODES"]
		if p_txt != _last_xy_puck_txt:
			_last_xy_puck_txt = p_txt
			_puck_count_label.text = p_txt
		if _xy_playfield.pad_mode == XyPerformancePad.PadMode.PRESET_MORPH:
			var pct_b := int(round(_xy_playfield.composite_x * 100.0))
			var pct_a := 100 - pct_b
			var m_txt := "A %d%% · B %d%%" % [pct_a, pct_b]
			if m_txt != _last_xy_morph_pct_txt:
				_last_xy_morph_pct_txt = m_txt
				_morph_pct_label.text = m_txt
		else:
			var x_txt := XyPerformancePad.format_param_value(_xy_playfield.x_param, _xy_playfield.composite_x) if _xy_playfield.morph_weight > 0.02 else "IDLE"
			var y_txt := XyPerformancePad.format_param_value(_xy_playfield.y_param, _xy_playfield.composite_y) if _xy_playfield.morph_weight > 0.02 else "IDLE"
			if x_txt != _last_xy_x_txt:
				_last_xy_x_txt = x_txt
				_x_val_label.text = x_txt
			if y_txt != _last_xy_y_txt:
				_last_xy_y_txt = y_txt
				_y_val_label.text = y_txt

	# Real-time Master Sidechain, Res Sweep LFO & Brickwall Limiter meters (only when FX/SPACE rack is visible!)
	if _synth_rack.visible and _rack_expanded and _page_fx.visible:
		if _res_sweep_monitor != null:
			_res_sweep_monitor.update_monitor(
				0,
				_synth.res_sweep_phase,
				_synth.res_sweep_value,
				_synth.res_sweep_enabled,
				_synth.res_sweep_depth,
				Color(0.14, 0.96, 0.88)
			)
		if _res_sweep_live_label != null:
			var sw_on := _synth.res_sweep_enabled and _synth.res_sweep_depth > 0.005
			var base_q := int(round(_synth.filter_res * 100.0))
			var live_q := int(round(_synth.effective_res_live * 100.0))
			var sw_txt := "Q:%d%%→%d%%" % [base_q, live_q] if sw_on else "Q: %d%%" % base_q
			if sw_txt != _last_res_sweep_txt or sw_on != _last_res_sweep_active:
				_last_res_sweep_txt = sw_txt
				_last_res_sweep_active = sw_on
				_res_sweep_live_label.text = sw_txt
				if sw_on:
					_res_sweep_live_label.add_theme_color_override("font_color", Color(0.20, 1.0, 0.86, 0.95))
				else:
					_res_sweep_live_label.add_theme_color_override("font_color", Color(0.64, 0.74, 0.88, 0.72))

		_sidechain_meter.update_meter(_synth.sidechain_gr, _synth.sidechain_enabled, _accent_color, delta)
		var sc_mode := 0
		var sc_txt := "0.0dB"
		if not _synth.sidechain_enabled:
			sc_mode = 1
			sc_txt = "BYP"
		elif _synth.sidechain_gr_db < -0.15:
			sc_mode = 2
			sc_txt = "%.1fdB" % _synth.sidechain_gr_db
		if sc_txt != _last_sc_text or sc_mode != _last_sc_mode:
			_last_sc_text = sc_txt
			_last_sc_mode = sc_mode
			_sidechain_gr_label.text = sc_txt
			if sc_mode == 1:
				_sidechain_gr_label.add_theme_color_override("font_color", Color(0.50, 0.56, 0.68, 0.62))
			elif sc_mode == 2:
				var gr_col := Color(0.95, 0.88, 0.98).lerp(Color(1.0, 0.34, 0.58), clampf(_synth.sidechain_gr * 1.4, 0.0, 1.0))
				_sidechain_gr_label.add_theme_color_override("font_color", gr_col)
			else:
				_sidechain_gr_label.add_theme_color_override("font_color", Color(0.72, 0.84, 0.96, 0.78))

		if _master_comp_meter != null:
			# Measure combined pre-Master-Bus-Compressor input peak from Synth + Beat buses
			var pre_lin := 0.0
			if _synth_bus_idx >= 0:
				var s_db := maxf(
					AudioServer.get_bus_peak_volume_left_db(_synth_bus_idx, 0),
					AudioServer.get_bus_peak_volume_right_db(_synth_bus_idx, 0)
				)
				if s_db > -100.0:
					pre_lin += db_to_linear(s_db)
			if _beat_bus_idx >= 0:
				var b_db := maxf(
					AudioServer.get_bus_peak_volume_left_db(_beat_bus_idx, 0),
					AudioServer.get_bus_peak_volume_right_db(_beat_bus_idx, 0)
				)
				if b_db > -100.0:
					pre_lin += db_to_linear(b_db)
			# Fallback to engine output peaks when AudioServer bus meters are idle (e.g. headless)
			var eng_sum_lin := _synth.output_peak_lin * 0.75 + _beat.output_peak_lin * 0.71
			pre_lin = maxf(pre_lin, eng_sum_lin)
			var in_db := 20.0 * log(maxf(pre_lin, 0.0001)) / log(10.0)
			var atk_sec := maxf(_master_comp_attack_ms * 0.001, 0.0005)
			var rel_sec := maxf(_master_comp_release_ms * 0.001, 0.020)
			var dt_c := minf(delta, 0.05)
			var env_coeff := 1.0 - exp(-dt_c / (atk_sec if in_db > _comp_env_db else rel_sec))
			_comp_env_db += (in_db - _comp_env_db) * clampf(env_coeff, 0.02, 1.0)

			var target_gr_db := 0.0
			if _master_comp_enabled:
				var knee_w := 3.0
				var diff_db := _comp_env_db - _master_comp_threshold_db
				var slope := 1.0 - (1.0 / maxf(_master_comp_ratio, 1.0))
				if diff_db > knee_w * 0.5:
					target_gr_db = -diff_db * slope
				elif diff_db > -knee_w * 0.5:
					var x := diff_db + knee_w * 0.5
					target_gr_db = -slope * (x * x) / (2.0 * knee_w)
			var gr_coeff := 1.0 - exp(-dt_c / (atk_sec if target_gr_db < _comp_gr_db_live else rel_sec))
			_comp_gr_db_live += (target_gr_db - _comp_gr_db_live) * clampf(gr_coeff, 0.05, 1.0)
			if not _master_comp_enabled or absf(_comp_gr_db_live) < 0.02:
				_comp_gr_db_live = 0.0
			var comp_gr_norm := clampf(-_comp_gr_db_live / 18.0, 0.0, 1.0)
			var comp_in_norm := clampf((_comp_env_db + 48.0) / 48.0, 0.0, 1.0)
			_master_comp_meter.update_meter(
				comp_gr_norm,
				_comp_gr_db_live,
				comp_in_norm,
				_master_comp_threshold_db,
				_master_comp_ratio,
				_master_comp_makeup_db,
				_master_comp_enabled,
				delta
			)

		if _master_limiter_meter != null:
			var eng_gr_db := minf(_synth.limiter_gr_db, _beat.limiter_gr_db)
			var bus_pk_db := maxf(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0))
			var eng_pk_db := maxf(_synth.output_peak_db, _beat.output_peak_db)
			var comb_pk_db := maxf(eng_pk_db, bus_pk_db) if bus_pk_db > -120.0 else eng_pk_db
			var comb_pk_lin := clampf(db_to_linear(comb_pk_db), 0.0, 1.2)
			if _master_limiter_enabled and comb_pk_db > _master_ceiling_db:
				var bus_gr_est := _master_ceiling_db - comb_pk_db
				eng_gr_db = minf(eng_gr_db, bus_gr_est)
				comb_pk_db = minf(comb_pk_db, _master_ceiling_db)
				comb_pk_lin = db_to_linear(comb_pk_db)
			var comb_gr_norm := clampf(-eng_gr_db / 12.0, 0.0, 1.0)
			var is_clip := (not _master_limiter_enabled) and (_synth.output_clipping or _beat.output_clipping or comb_pk_db >= -0.05)
			_master_limiter_meter.update_meter(
				comb_gr_norm,
				eng_gr_db,
				comb_pk_lin,
				comb_pk_db,
				_master_ceiling_db,
				_master_tube_drive,
				_master_limiter_enabled,
				is_clip,
				delta
			)

	# Live Chromatic Note Tuner readout (works seamlessly across all tabs & modes)
	var tuner_active := (_synth.active_voice_count > 0 or _synth.primary_note != "---") and _synth.primary_freq > 15.0
	var idle_str := "READY"
	if _midi_rec.recording:
		var m_secs := int(floor(_midi_rec.elapsed_seconds))
		idle_str = "● MIDI %d:%02d (%d)" % [m_secs / 60, m_secs % 60, _midi_rec.get_total_event_count()]
	elif _active_tab == ActiveTab.SEQ_LOOP:
		var seq_tag := "REC" if _step_seq.recording else ("SEQ" if _step_seq.playing else "LOOP SEQ")
		idle_str = "%s %02d/%d" % [seq_tag, _step_seq.current_step + 1, _step_seq.get_total_steps()]
	elif _active_tab == ActiveTab.LAUNCH_PADS:
		var l_chord := _launch_engine.get_active_chord_label()
		if not l_chord.is_empty():
			idle_str = "PAD · %s" % l_chord
		elif _launch_playfield.edit_mode:
			idle_str = "EDIT PAD %02d" % (_launch_playfield.selected_pad_idx + 1)
		else:
			idle_str = "LAUNCH %02d/16" % (_launch_engine.current_step + 1)
	elif _active_tab == ActiveTab.BEAT_PAD:
		idle_str = "%s %02d/16" % [_beat.get_pattern_name(), _beat.current_step + 1]
	elif _xy_pad_mode:
		idle_str = "XY PAD %d BPM" % int(round(_beat.bpm)) if _beat.playing else "XY MORPH PAD"
	elif _playfield.theremin_mode:
		if _air_theremin.enabled:
			idle_str = "AIR CAM LIVE" if _air_theremin.is_live_camera() else ("AIR HOVER" if _air_theremin.using_fallback else "AIR CAM...")
		else:
			idle_str = "THEREMIN %d" % int(round(_beat.bpm)) if _beat.playing else "THEREMIN"
	elif _playfield.harp_mode:
		idle_str = "HARP %d BPM" % int(round(_beat.bpm)) if _beat.playing else "LASER HARP"
	elif _synth.is_smart_chord_active() and not _synth.prog_chord_label.is_empty():
		idle_str = "CHORD · %s" % _synth.prog_chord_label
	elif _mic.enabled and _mic.is_locked():
		idle_str = "MIC · %s" % _mic.get_lock_badge_text()
	elif _beat.playing:
		idle_str = "%s %d BPM" % [_beat.get_pattern_name(), int(round(_beat.bpm))]
	else:
		idle_str = "CHROMATIC TUNER"

	var midi_badge := ""
	if _midi_rec.recording:
		var mb_secs := int(floor(_midi_rec.elapsed_seconds))
		midi_badge = "●%d:%02d" % [mb_secs / 60, mb_secs % 60]

	var tuner_accent := Color(1.0, 0.24, 0.36) if _midi_rec.recording else (_accent_color if _active_tab != ActiveTab.BEAT_PAD else _beat.get_pattern_accent())
	_tuner.update_tuner(
		_synth.primary_freq,
		tuner_active,
		_synth.active_voice_count,
		idle_str,
		tuner_accent,
		_midi_rec.recording,
		midi_badge
	)
	if _tuner_panel != null and _tuner_panel.is_open():
		var src_lbl := "SYNTH"
		if _midi_in.active_midi_note_count > 0:
			src_lbl = "MIDI IN"
		elif _active_tab == ActiveTab.LAUNCH_PADS:
			src_lbl = "LAUNCH"
		elif _active_tab == ActiveTab.SEQ_LOOP:
			src_lbl = "SEQ"
		elif _active_tab == ActiveTab.BEAT_PAD:
			src_lbl = "BEAT PAD"
		elif _xy_pad_mode:
			src_lbl = "XY PAD"
		elif _playfield.theremin_mode:
			src_lbl = "AIR CAM" if _air_theremin.enabled else "THEREMIN"
		elif _playfield.harp_mode:
			src_lbl = "LASER HARP"
		elif _synth.arp_enabled:
			src_lbl = "ARP"
		_tuner_panel.update_tuner(
			_synth.primary_freq,
			tuner_active,
			_synth.active_voice_count,
			src_lbl,
			tuner_accent
		)

	# Live MIDI IN button activity pulse & floating drawer monitor
	var midi_flash_now := _midi_in.activity_flash > 0.08
	if midi_flash_now != _midi_btn_flash_on:
		_midi_btn_flash_on = midi_flash_now
		_refresh_ui_state()
	if _midi_in_btn != null:
		if _midi_in.activity_flash > 0.01:
			var boost := 1.0 + _midi_in.activity_flash * 0.45
			_midi_in_btn.self_modulate = Color(boost, boost, boost, 1.0)
		elif _midi_in_btn.self_modulate != Color.WHITE:
			_midi_in_btn.self_modulate = Color.WHITE
	if _midi_panel != null and _midi_panel.is_open():
		_midi_panel.update_live_monitor()

	# Reactive TopPanel border breathing with combined Synth RMS, Beat Kick energy, Mic pulse & MIDI REC pulse
	if _top_panel_sb != null:
		var mic_e := (_mic.mic_beat_pulse * 0.45 + _mic.mic_level * 0.25) if _mic.is_listening() else 0.0
		var energy := clampf(_synth.rms_level * 2.2 + _beat.kick_env * 0.75 + _synth.sidechain_gr * 0.45 + mic_e, 0.0, 1.0)
		var base_col := Color(1.0, 0.24, 0.36) if _midi_rec.recording else (_accent_color if _active_tab != ActiveTab.BEAT_PAD else _beat.get_pattern_accent())
		var target_a := clampf((0.62 if _midi_rec.recording else 0.32) + energy * 0.48, 0.28, 0.96)
		var cur_bc := _top_panel_sb.border_color
		var want_bc := Color(base_col.r, base_col.g, base_col.b, target_a)
		if absf(cur_bc.r - want_bc.r) > 0.01 or absf(cur_bc.g - want_bc.g) > 0.01 or absf(cur_bc.b - want_bc.b) > 0.01 or absf(cur_bc.a - want_bc.a) > 0.015:
			_top_panel_sb.border_color = cur_bc.lerp(want_bc, clampf(delta * 16.0, 0.0, 1.0))

	# Live Mic listening indicator & pulsing status pill
	if _mic.enabled:
		_mic_pulse_time += delta * (6.2 if _mic.is_locked() else 4.2)
		var pulse := 0.55 + 0.45 * sin(_mic_pulse_time)
		var beat_boost := clampf(_mic.mic_beat_pulse * 0.65, 0.0, 0.65)
		var pill_col := Color(0.16, 1.0, 0.74) if _mic.is_locked() else (Color(1.0, 0.74, 0.22) if _mic.status == MicAudioAnalyzer.Status.REQUESTING else Color(0.10, 0.92, 1.0))
		if _mic_status_pill != null:
			if not _mic_status_pill.visible:
				_mic_status_pill.visible = true
			if _mic_status_lbl != null:
				var want_badge := _mic.get_lock_badge_text()
				if want_badge != _last_mic_badge_txt:
					_last_mic_badge_txt = want_badge
					_mic_status_lbl.text = want_badge
			if _mic_status_dot != null:
				_mic_status_dot.modulate.a = clampf(pulse + beat_boost, 0.35, 1.0)
				_mic_status_dot.add_theme_color_override("font_color", pill_col)
			if _mic_status_sb != null:
				_mic_status_sb.border_color = Color(pill_col.r, pill_col.g, pill_col.b, clampf(0.42 + pulse * 0.35 + beat_boost * 0.25, 0.35, 1.0))
			if _mic_level_bar != null:
				_mic_level_bar.value = clampf(_mic.mic_level + _mic.mic_beat_pulse * 0.25, 0.0, 1.0)
			if _mic_level_fill_sb != null:
				_mic_level_fill_sb.bg_color = Color(pill_col.r, pill_col.g, pill_col.b, 0.95)
		var want_mic_btn := "MIC..." if _mic.status == MicAudioAnalyzer.Status.REQUESTING else "● MIC"
		if _last_mic_btn_txt != want_mic_btn:
			_refresh_ui_state()
	elif _mic_status_pill != null and _mic_status_pill.visible:
		_mic_status_pill.visible = false

	# Sync Air Cam button badge if camera permission resolves asynchronously on web
	if _playfield.theremin_mode and _air_theremin.enabled:
		var want_air_txt := "● AIR" if _air_theremin.is_live_camera() else ("AIR FB" if _air_theremin.using_fallback else "CAM...")
		if _air_cam_btn.text != want_air_txt:
			_refresh_ui_state()

	# Live Smart Chord Progression / Generative Arpeggiator / MIDI Arp Pool status in ARP/CHORD rack (dirty-checked)
	var prog_is_gen := _synth.arp_enabled and _synth.arp_mode == SynthPresets.ArpMode.GENERATIVE
	var prog_txt := "MANUAL HARMONY"
	if prog_is_gen:
		var vel_pct := int(round(_synth.gen_touch_velocity * 100.0))
		prog_txt = "GEN · %s · VEL %d%%" % [_synth.gen_chord_label, vel_pct]
	elif _synth.is_smart_chord_active():
		var p_data := SynthPresets.get_chord_progression(_synth.chord_prog_index)
		prog_txt = "%s · NOW: %s" % [str(p_data.get("name", "")), _synth.prog_chord_label]
	elif _synth.arp_enabled and _synth.arp_pool_size >= 2:
		prog_txt = "ARP POOL · %d NOTES%s" % [_synth.arp_pool_size, " [LATCH]" if _synth.has_arp_latch_voices() else ""]
	elif _synth.arp_enabled and _synth.has_arp_latch_voices():
		prog_txt = "ARP LATCHED · %d NOTE" % maxi(_synth.arp_pool_size, 1)
	if prog_txt != _last_prog_text or prog_is_gen != _last_prog_is_gen:
		_last_prog_text = prog_txt
		_last_prog_is_gen = prog_is_gen
		_prog_status_label.text = prog_txt
		var use_cyan := prog_is_gen or (_synth.arp_enabled and (_synth.arp_pool_size >= 2 or _synth.has_arp_latch_voices()))
		_prog_status_label.add_theme_color_override("font_color", Color(0.16, 1.0, 0.74) if use_cyan else Color(0.96, 0.35, 0.88))

	# Live MIDI session recording timer, live event count & export confirmation flashes
	if _midi_rec.recording:
		var secs := int(floor(_midi_rec.elapsed_seconds))
		var rec_lbl := "● %d:%02d" % [secs / 60, secs % 60]
		if _midi_rec_btn.text != rec_lbl:
			_midi_rec_btn.text = rec_lbl
		if _midi_rec.has_midi_data() and _midi_export_flash_timer <= 0.0:
			var ev_tot := _midi_rec.get_total_event_count()
			var want_exp := "SAVE .MID (%d)" % ev_tot if ev_tot < 1000 else "SAVE .MID"
			if _midi_export_btn.text != want_exp:
				_midi_export_btn.text = want_exp
	if _midi_export_flash_timer > 0.0:
		_midi_export_flash_timer = maxf(0.0, _midi_export_flash_timer - delta)
		if _midi_export_flash_timer <= 0.0:
			_refresh_ui_state()
	if _seq_export_flash_timer > 0.0:
		_seq_export_flash_timer = maxf(0.0, _seq_export_flash_timer - delta)
		if _seq_export_flash_timer <= 0.0:
			_refresh_ui_state()
	if _launch_capture_flash_timer > 0.0:
		_launch_capture_flash_timer = maxf(0.0, _launch_capture_flash_timer - delta)
		if _launch_capture_flash_timer <= 0.0:
			_refresh_ui_state()

	_clear_drone_btn.visible = _synth.drone_hold or _synth.has_drone_voices()

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_hint_fading = true

	if _hint_fading and _hint_alpha > 0.0:
		_hint_alpha = maxf(0.0, _hint_alpha - delta * 1.4)
		_hint_label.modulate.a = _hint_alpha
		if _hint_alpha <= 0.01:
			_hint_label.visible = false
			_hint_label.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0, 0.82))


func _setup_storage() -> void:
	if PillowfortStorage == null:
		return
	_unsub_auto_save = PillowfortStorage.on_auto_save(func(_reason: String) -> Dictionary:
		return {
			STORAGE_KEY: {
				"schemaVersion": 11,
				"preset": _active_preset_idx,
				"bank_idx": _active_bank_idx,
				"palette_idx": _active_palette_idx,
				"swarm_mode": _particle_swarm.swarm_mode,
				"gen_particles_mode": _gen_particles.gen_mode,
				"viz_mode": _spectrum_viz.viz_mode,
				"waveform": _synth.waveform,
				"scale_mode": _synth.scale_mode,
				"root_semitone": _synth.root_semitone,
				"octave": _synth.octave,
				"filter_mode": _synth.filter_mode,
				"filter_cutoff": snappedf(_synth.filter_cutoff, 0.01),
				"filter_res": snappedf(_synth.filter_res, 0.01),
				"filter_env": snappedf(_synth.filter_env_amt, 0.01),
				"sub_level": snappedf(_synth.sub_level, 0.01),
				"detune": snappedf(_synth.detune, 0.01),
				"glide": snappedf(_synth.glide_amount, 0.01),
				"attack": snappedf(_synth.env_attack, 0.005),
				"release": snappedf(_synth.env_release, 0.02),
				"chord_mode": _synth.chord_mode,
				"chord_prog": _synth.chord_prog_index,
				"smart_chord_enabled": _synth.smart_chord_enabled,
				"prog_step_mode": _synth.prog_step_mode,
				"prog_variation": _synth.prog_variation,
				"arp_enabled": _synth.arp_enabled,
				"arp_mode": _synth.arp_mode,
				"arp_rate": _synth.arp_rate,
				"arp_octaves": _synth.arp_octaves,
				"arp_rhythm_length": _synth.arp_rhythm_length,
				"arp_rhythm_preset": _synth.arp_rhythm_preset,
				"arp_gate_length": snappedf(_synth.arp_gate_length, 0.01),
				"arp_swing": snappedf(_synth.arp_swing, 0.01),
				"arp_latch": _synth.arp_latch,
				"arp_rhythm_steps": Array(_synth.arp_rhythm_steps),
				"seq_clock_div": _step_seq.clock_div,
				"seq_gate": snappedf(_step_seq.gate_length, 0.01),
				"seq_swing": snappedf(_step_seq.swing, 0.01),
				"seq_midi_mode": _step_seq.midi_seq_mode,
				"overdrive": snappedf(_synth.overdrive, 0.01),
				"bitcrush": snappedf(_synth.bitcrush, 0.01),
				"vinyl_enabled": _synth.vinyl_enabled,
				"vinyl_warmth": snappedf(_synth.vinyl_warmth, 0.01),
				"vinyl_crackle": snappedf(_synth.vinyl_crackle, 0.01),
				"chorus_mix": snappedf(_synth.chorus_mix, 0.01),
				"reverb_enabled": _synth.reverb_enabled,
				"reverb_mix": snappedf(_synth.reverb_mix, 0.01),
				"reverb_room_size": snappedf(_synth.reverb_room_size, 0.01),
				"reverb_damping": snappedf(_synth.reverb_damping, 0.01),
				"reverb_stereo_width": snappedf(_synth.reverb_stereo_width, 0.01),
				"reverb_preset": _synth.reverb_preset,
				"echo_enabled": _synth.echo_enabled,
				"echo_mix": snappedf(_synth.echo_mix, 0.01),
				"echo_time": snappedf(_synth.echo_time, 0.01),
				"echo_feedback": snappedf(_synth.echo_feedback, 0.01),
				"delay_sync_mode": _synth.delay_sync_mode,
				"delay_damping": snappedf(_synth.delay_damping, 0.01),
				"delay_ping_pong": _synth.delay_ping_pong,
				"lfo_depth": snappedf(_synth.lfo_depth, 0.01),
				"res_sweep_enabled": _synth.res_sweep_enabled,
				"res_sweep_rate": snappedf(_synth.res_sweep_rate, 0.01),
				"res_sweep_depth": snappedf(_synth.res_sweep_depth, 0.01),
				"lfo1_enabled": _synth.lfo1_enabled,
				"lfo1_waveform": _synth.lfo1_waveform,
				"lfo1_sync": _synth.lfo1_sync,
				"lfo1_rate_hz": snappedf(_synth.lfo1_rate_hz, 0.05),
				"lfo1_sync_div": _synth.lfo1_sync_div,
				"lfo1_to_cutoff": snappedf(_synth.lfo1_to_cutoff, 0.01),
				"lfo1_to_pitch": snappedf(_synth.lfo1_to_pitch, 0.01),
				"lfo1_to_pan": snappedf(_synth.lfo1_to_pan, 0.01),
				"lfo2_enabled": _synth.lfo2_enabled,
				"lfo2_waveform": _synth.lfo2_waveform,
				"lfo2_sync": _synth.lfo2_sync,
				"lfo2_rate_hz": snappedf(_synth.lfo2_rate_hz, 0.05),
				"lfo2_sync_div": _synth.lfo2_sync_div,
				"lfo2_to_cutoff": snappedf(_synth.lfo2_to_cutoff, 0.01),
				"lfo2_to_pitch": snappedf(_synth.lfo2_to_pitch, 0.01),
				"lfo2_to_pan": snappedf(_synth.lfo2_to_pan, 0.01),
				"sidechain_enabled": _synth.sidechain_enabled,
				"sidechain_depth": snappedf(_synth.sidechain_depth, 0.01),
				"sidechain_release": snappedf(_synth.sidechain_release, 0.01),
				"spatial_x": snappedf(_spatial_x, 0.01),
				"spatial_z": snappedf(_spatial_z, 0.01),
				"stereo_width": snappedf(_stereo_width, 0.01),
				"spatial_auto_pan": _spatial_auto_pan,
				"master_input_gain_db": snappedf(_master_input_gain_db, 0.5),
				"master_tube_drive": snappedf(_master_tube_drive, 0.01),
				"master_limiter_enabled": _master_limiter_enabled,
				"master_ceiling_db": snappedf(_master_ceiling_db, 0.1),
				"master_comp_enabled": _master_comp_enabled,
				"master_comp_threshold_db": snappedf(_master_comp_threshold_db, 0.5),
				"master_comp_ratio": snappedf(_master_comp_ratio, 0.1),
				"master_comp_attack_ms": snappedf(_master_comp_attack_ms, 0.5),
				"master_comp_release_ms": snappedf(_master_comp_release_ms, 5.0),
				"master_comp_makeup_db": snappedf(_master_comp_makeup_db, 0.5),
				"gyro_enabled": _gyro.enabled,
				"gyro_sens": snappedf(_gyro.sensitivity, 0.05),
				"gyro_fx_warp": _gyro_fx_warp,
				"beat_pattern": _beat.pattern_index,
				"beat_kit": _beat.kit_index,
				"beat_bpm": int(round(_beat.bpm)),
				"beat_swing": snappedf(_beat.swing, 0.01),
				"beat_humanize": snappedf(_beat.humanize, 0.02),
				"beat_pitch": snappedf(_beat.kit_pitch, 0.5),
				"beat_decay": snappedf(_beat.kit_decay, 0.05),
				"beat_vol": snappedf(_beat.master_volume, 0.01),
				"beat_xy_x": snappedf(_beat.xy_x, 0.01),
				"beat_xy_y": snappedf(_beat.xy_y, 0.01),
				"harp_mode": _playfield.harp_mode,
				"theremin_mode": _playfield.theremin_mode,
				"xy_pad_mode": _xy_pad_mode,
				"xy_pad_submode": _xy_playfield.pad_mode,
				"xy_x_param": _xy_playfield.x_param,
				"xy_y_param": _xy_playfield.y_param,
				"xy_latch": _xy_playfield.latch_enabled,
				"xy_morph_a_idx": _morph_a_idx,
				"xy_morph_b_idx": _morph_b_idx,
				"xy_morph_y_target": _xy_playfield.morph_y_target,
				"xy_morph_x": snappedf(_xy_playfield.morph_anchor.x, 0.005),
				"xy_morph_y": snappedf(_xy_playfield.morph_anchor.y, 0.005),
				"ui_size_tier": _ui_size_tier,
				"tuner_a4_ref": _tuner_a4_ref,
				"midi_channel_filter": _midi_in.channel_filter,
				"midi_velocity_curve": _midi_in.velocity_curve,
				"midi_pb_range": _midi_in.pitch_bend_range,
				"launch_pads": _launch_engine.serialize_state(),
			}
		}
	, {"intervalMs": 15000})

	await _load_user_presets()
	if not is_inside_tree():
		return

	var res := await PillowfortStorage.get_value(STORAGE_KEY, null)
	if not is_inside_tree():
		return
	if res.get("ok", false) and res.get("data") is Dictionary:
		var d: Dictionary = res["data"]
		_active_preset_idx = clampi(int(d.get("preset", 0)), -1, SynthPresets.PRESETS.size() - 1)
		_active_bank_idx = clampi(int(d.get("bank_idx", -1)), -1, _all_bank_presets.size() - 1)
		_active_palette_idx = clampi(int(d.get("palette_idx", 0)), 0, SynthPresets.COLOR_PALETTES.size() - 1)
		_particle_swarm.set_swarm_mode(int(d.get("swarm_mode", ParticleSwarmVisualizer.SwarmMode.SWIRL)))
		_gen_particles.set_gen_mode(int(d.get("gen_particles_mode", GenerativeParticleVisualizer.GenMode.NEBULA)))
		_spectrum_viz.set_viz_mode(int(d.get("viz_mode", SpectrumVisualizer.VizMode.SPECTRUM)))
		if _active_bank_idx >= 0 and _active_bank_idx < _all_bank_presets.size():
			var sb_e: Dictionary = _all_bank_presets[_active_bank_idx]
			_patch_accent_color = sb_e.get("accent", Color(0.10, 0.92, 1.0))
			_bank_desc_label.text = str(sb_e.get("subtitle", ""))
		elif _active_preset_idx >= 0:
			var pr_e: Dictionary = SynthPresets.PRESETS[_active_preset_idx]
			_patch_accent_color = pr_e.get("accent", Color(0.10, 0.92, 1.0))
			_bank_desc_label.text = "Quick Patch · %s" % str(pr_e.get("full_name", ""))
		_sync_visual_palette()
		_synth.waveform = clampi(int(d.get("waveform", _synth.waveform)), 0, SynthPresets.WAVEFORM_NAMES.size() - 1)
		_synth.scale_mode = clampi(int(d.get("scale_mode", _synth.scale_mode)), 0, SynthPresets.SCALE_NAMES.size() - 1)
		_synth.root_semitone = posmod(int(d.get("root_semitone", _synth.root_semitone)), 12)
		_synth.octave = clampi(int(d.get("octave", _synth.octave)), -2, 2)
		_synth.filter_mode = clampi(int(d.get("filter_mode", _synth.filter_mode)), 0, SynthPresets.FILTER_NAMES.size() - 1)
		_synth.filter_cutoff = clampf(float(d.get("filter_cutoff", _synth.filter_cutoff)), 0.0, 1.0)
		_synth.filter_res = clampf(float(d.get("filter_res", _synth.filter_res)), 0.0, 1.0)
		_synth.filter_env_amt = clampf(float(d.get("filter_env", _synth.filter_env_amt)), 0.0, 1.0)
		_synth.sub_level = clampf(float(d.get("sub_level", _synth.sub_level)), 0.0, 1.0)
		_synth.detune = clampf(float(d.get("detune", _synth.detune)), 0.0, 1.0)
		_synth.glide_amount = clampf(float(d.get("glide", _synth.glide_amount)), 0.0, 1.0)
		_synth.env_attack = clampf(float(d.get("attack", _synth.env_attack)), 0.005, 0.6)
		_synth.env_release = clampf(float(d.get("release", _synth.env_release)), 0.04, 1.4)
		_synth.chord_mode = clampi(int(d.get("chord_mode", _synth.chord_mode)), 0, SynthPresets.CHORD_NAMES.size() - 1)
		_synth.set_chord_progression(clampi(int(d.get("chord_prog", _synth.chord_prog_index)), 0, SynthPresets.CHORD_PROGRESSIONS.size() - 1))
		if d.has("smart_chord_enabled"):
			_synth.set_smart_chord_enabled(bool(d.get("smart_chord_enabled", false)))
		_synth.set_prog_step_mode(int(d.get("prog_step_mode", 0)))
		_synth.prog_variation = maxi(int(d.get("prog_variation", 0)), 0)
		_synth.arp_enabled = bool(d.get("arp_enabled", _synth.arp_enabled))
		_synth.arp_mode = clampi(int(d.get("arp_mode", _synth.arp_mode)), 0, SynthPresets.ARP_MODE_NAMES.size() - 1)
		_synth.arp_rate = clampi(int(d.get("arp_rate", _synth.arp_rate)), 0, SynthPresets.ARP_RATE_NAMES.size() - 1)
		_synth.arp_octaves = clampi(int(d.get("arp_octaves", _synth.arp_octaves)), 1, 3)
		_synth.set_arp_rhythm_length(int(d.get("arp_rhythm_length", _synth.arp_rhythm_length)))
		_synth.arp_gate_length = clampf(float(d.get("arp_gate_length", _synth.arp_gate_length)), 0.15, 0.98)
		_synth.arp_swing = clampf(float(d.get("arp_swing", _synth.arp_swing)), 0.0, 0.35)
		_synth.set_arp_latch(bool(d.get("arp_latch", false)))
		_step_seq.set_clock_div(int(d.get("seq_clock_div", SynthPresets.ArpRate.SIXTEENTH)))
		_step_seq.set_gate_length(float(d.get("seq_gate", _step_seq.gate_length)))
		_step_seq.set_swing(float(d.get("seq_swing", _step_seq.swing)))
		_step_seq.midi_seq_mode = clampi(int(d.get("seq_midi_mode", StepSequencer.MidiSeqMode.RECORD_ONLY)), 0, StepSequencer.MIDI_SEQ_MODE_NAMES.size() - 1)
		var saved_rp := int(d.get("arp_rhythm_preset", _synth.arp_rhythm_preset))
		if d.has("arp_rhythm_steps") and d["arp_rhythm_steps"] is Array:
			var raw_arr: Array = d["arp_rhythm_steps"]
			if _synth.arp_rhythm_steps.size() != 16:
				_synth.arp_rhythm_steps.resize(16)
			for i in range(16):
				_synth.arp_rhythm_steps[i] = clampi(int(raw_arr[i]), 0, 3) if i < raw_arr.size() else 1
			_synth.arp_rhythm_preset = saved_rp
		elif saved_rp >= 0:
			_synth.apply_arp_rhythm_preset(saved_rp)
		_synth.overdrive = clampf(float(d.get("overdrive", _synth.overdrive)), 0.0, 1.0)
		_synth.bitcrush = clampf(float(d.get("bitcrush", _synth.bitcrush)), 0.0, 1.0)
		_synth.vinyl_enabled = bool(d.get("vinyl_enabled", _synth.vinyl_enabled))
		_synth.vinyl_warmth = clampf(float(d.get("vinyl_warmth", _synth.vinyl_warmth)), 0.0, 1.0)
		_synth.vinyl_crackle = clampf(float(d.get("vinyl_crackle", _synth.vinyl_crackle)), 0.0, 1.0)
		_synth.chorus_mix = clampf(float(d.get("chorus_mix", _synth.chorus_mix)), 0.0, 1.0)
		_synth.reverb_mix = clampf(float(d.get("reverb_mix", _synth.reverb_mix)), 0.0, 1.0)
		_synth.set_reverb_preset(int(d.get("reverb_preset", _synth.reverb_preset)), true)
		if d.has("reverb_enabled"):
			_synth.reverb_enabled = bool(d.get("reverb_enabled", true))
		if d.has("reverb_room_size"):
			_synth.reverb_room_size = clampf(float(d.get("reverb_room_size", _synth.reverb_room_size)), 0.0, 1.0)
		if d.has("reverb_damping"):
			_synth.reverb_damping = clampf(float(d.get("reverb_damping", _synth.reverb_damping)), 0.0, 1.0)
		if d.has("reverb_stereo_width"):
			_synth.reverb_stereo_width = clampf(float(d.get("reverb_stereo_width", _synth.reverb_stereo_width)), 0.0, 2.0)
		_synth.echo_enabled = bool(d.get("echo_enabled", _synth.echo_enabled))
		_synth.echo_mix = clampf(float(d.get("echo_mix", _synth.echo_mix)), 0.0, 1.0)
		_synth.echo_time = clampf(float(d.get("echo_time", _synth.echo_time)), 0.06, 1.00)
		_synth.echo_feedback = clampf(float(d.get("echo_feedback", _synth.echo_feedback)), 0.0, 0.85)
		_synth.delay_sync_mode = clampi(int(d.get("delay_sync_mode", _synth.delay_sync_mode)), 0, SynthEngine.DELAY_SYNC_NAMES.size() - 1)
		_synth.delay_damping = clampf(float(d.get("delay_damping", _synth.delay_damping)), 0.0, 1.0)
		_synth.delay_ping_pong = bool(d.get("delay_ping_pong", _synth.delay_ping_pong))
		_synth.lfo_depth = clampf(float(d.get("lfo_depth", _synth.lfo_depth)), 0.0, 1.0)
		_synth.res_sweep_enabled = bool(d.get("res_sweep_enabled", _synth.res_sweep_enabled))
		_synth.res_sweep_rate = clampf(float(d.get("res_sweep_rate", _synth.res_sweep_rate)), 0.08, 8.0)
		_synth.res_sweep_depth = clampf(float(d.get("res_sweep_depth", _synth.res_sweep_depth)), 0.0, 1.0)
		_synth.lfo1_enabled = bool(d.get("lfo1_enabled", _synth.lfo1_enabled))
		_synth.lfo1_waveform = clampi(int(d.get("lfo1_waveform", _synth.lfo1_waveform)), 0, SynthEngine.LFO_WAVE_NAMES.size() - 1)
		_synth.lfo1_sync = bool(d.get("lfo1_sync", _synth.lfo1_sync))
		_synth.lfo1_rate_hz = clampf(float(d.get("lfo1_rate_hz", _synth.lfo1_rate_hz)), 0.10, 16.0)
		_synth.lfo1_sync_div = clampi(int(d.get("lfo1_sync_div", _synth.lfo1_sync_div)), 0, SynthEngine.LFO_SYNC_NAMES.size() - 1)
		_synth.lfo1_to_cutoff = clampf(float(d.get("lfo1_to_cutoff", _synth.lfo1_to_cutoff)), 0.0, 1.0)
		_synth.lfo1_to_pitch = clampf(float(d.get("lfo1_to_pitch", _synth.lfo1_to_pitch)), 0.0, 1.0)
		_synth.lfo1_to_pan = clampf(float(d.get("lfo1_to_pan", _synth.lfo1_to_pan)), 0.0, 1.0)
		_synth.lfo2_enabled = bool(d.get("lfo2_enabled", _synth.lfo2_enabled))
		_synth.lfo2_waveform = clampi(int(d.get("lfo2_waveform", _synth.lfo2_waveform)), 0, SynthEngine.LFO_WAVE_NAMES.size() - 1)
		_synth.lfo2_sync = bool(d.get("lfo2_sync", _synth.lfo2_sync))
		_synth.lfo2_rate_hz = clampf(float(d.get("lfo2_rate_hz", _synth.lfo2_rate_hz)), 0.10, 16.0)
		_synth.lfo2_sync_div = clampi(int(d.get("lfo2_sync_div", _synth.lfo2_sync_div)), 0, SynthEngine.LFO_SYNC_NAMES.size() - 1)
		_synth.lfo2_to_cutoff = clampf(float(d.get("lfo2_to_cutoff", _synth.lfo2_to_cutoff)), 0.0, 1.0)
		_synth.lfo2_to_pitch = clampf(float(d.get("lfo2_to_pitch", _synth.lfo2_to_pitch)), 0.0, 1.0)
		_synth.lfo2_to_pan = clampf(float(d.get("lfo2_to_pan", _synth.lfo2_to_pan)), 0.0, 1.0)
		_synth.sidechain_enabled = bool(d.get("sidechain_enabled", _synth.sidechain_enabled))
		_synth.sidechain_depth = clampf(float(d.get("sidechain_depth", _synth.sidechain_depth)), 0.0, 1.0)
		_synth.sidechain_release = clampf(float(d.get("sidechain_release", _synth.sidechain_release)), 0.05, 0.75)
		_spatial_x = clampf(float(d.get("spatial_x", 0.0)), -1.0, 1.0)
		_spatial_z = clampf(float(d.get("spatial_z", 0.0)), -1.0, 1.0)
		_stereo_width = clampf(float(d.get("stereo_width", 1.0)), 0.0, 2.0)
		_spatial_auto_pan = bool(d.get("spatial_auto_pan", false))
		_sync_master_spatial()
		_master_input_gain_db = clampf(float(d.get("master_input_gain_db", 0.0)), -12.0, 12.0)
		_master_tube_drive = clampf(float(d.get("master_tube_drive", 0.18)), 0.0, 1.0)
		_master_limiter_enabled = bool(d.get("master_limiter_enabled", true))
		_master_ceiling_db = clampf(float(d.get("master_ceiling_db", -0.3)), -6.0, -0.1)
		_master_comp_enabled = bool(d.get("master_comp_enabled", true))
		_master_comp_threshold_db = clampf(float(d.get("master_comp_threshold_db", -12.0)), -36.0, 0.0)
		_master_comp_ratio = clampf(float(d.get("master_comp_ratio", 2.5)), 1.5, 12.0)
		_master_comp_attack_ms = clampf(float(d.get("master_comp_attack_ms", 12.0)), 0.5, 50.0)
		_master_comp_release_ms = clampf(float(d.get("master_comp_release_ms", 120.0)), 20.0, 500.0)
		_master_comp_makeup_db = clampf(float(d.get("master_comp_makeup_db", 2.0)), 0.0, 18.0)
		_sync_master_compressor()
		_sync_master_output()
		_gyro.enabled = bool(d.get("gyro_enabled", true))
		_gyro.sensitivity = clampf(float(d.get("gyro_sens", 1.0)), 0.2, 2.5)
		_gyro_fx_warp = bool(d.get("gyro_fx_warp", true))
		_beat.apply_pattern(int(d.get("beat_pattern", 0)), false)
		if d.has("beat_kit"):
			_beat.apply_kit(int(d.get("beat_kit", 0)))
		_beat.set_bpm(float(d.get("beat_bpm", _beat.bpm)))
		_beat.swing = clampf(float(d.get("beat_swing", _beat.swing)), 0.0, 0.35)
		_beat.humanize = clampf(float(d.get("beat_humanize", 0.0)), 0.0, 1.0)
		_beat.kit_pitch = clampf(float(d.get("beat_pitch", _beat.kit_pitch)), -6.0, 6.0)
		_beat.kit_decay = clampf(float(d.get("beat_decay", _beat.kit_decay)), 0.5, 1.8)
		_beat.master_volume = clampf(float(d.get("beat_vol", _beat.master_volume)), 0.0, 1.0)
		_beat.xy_x = clampf(float(d.get("beat_xy_x", _beat.xy_x)), 0.0, 1.0)
		_beat.xy_y = clampf(float(d.get("beat_xy_y", _beat.xy_y)), 0.0, 1.0)
		_xy_playfield.set_axes(
			int(d.get("xy_x_param", SynthEngine.XyParam.FILTER_CUTOFF)),
			int(d.get("xy_y_param", SynthEngine.XyParam.RESONANCE))
		)
		_xy_playfield.set_latch_enabled(bool(d.get("xy_latch", false)))
		_morph_a_idx = clampi(int(d.get("xy_morph_a_idx", 0)), 0, maxi(_all_bank_presets.size() - 1, 0))
		_morph_b_idx = clampi(int(d.get("xy_morph_b_idx", 1)), 0, maxi(_all_bank_presets.size() - 1, 0))
		_sync_preset_morph_pair()
		_xy_playfield.set_morph_y_target(int(d.get("xy_morph_y_target", SynthEngine.MorphYTarget.BRIGHTNESS)))
		_xy_playfield.set_morph_position(
			float(d.get("xy_morph_x", 0.5)),
			float(d.get("xy_morph_y", 0.5))
		)
		_xy_playfield.set_pad_mode(int(d.get("xy_pad_submode", XyPerformancePad.PadMode.AXES)))
		if bool(d.get("xy_pad_mode", false)):
			_set_xy_pad_mode(true)
		elif bool(d.get("theremin_mode", false)):
			_synth.set_preset_morph(false, _xy_playfield.composite_x, _xy_playfield.composite_y, _xy_playfield.morph_y_target)
			_playfield.set_theremin_mode(true)
		else:
			_synth.set_preset_morph(false, _xy_playfield.composite_x, _xy_playfield.composite_y, _xy_playfield.morph_y_target)
			_playfield.set_harp_mode(bool(d.get("harp_mode", false)))
		if d.has("launch_pads") and d["launch_pads"] is Dictionary:
			_launch_engine.deserialize_state(d["launch_pads"] as Dictionary)
		var saved_ui_tier := clampi(int(d.get("ui_size_tier", 0)), 0, UI_SIZE_SCALES.size() - 1)
		if saved_ui_tier != _ui_size_tier:
			_apply_ui_size_tier(saved_ui_tier, false)
		var saved_a4 := clampf(float(d.get("tuner_a4_ref", 440.0)), 400.0, 480.0)
		_tuner_a4_ref = saved_a4
		_tuner.set_a4_reference(saved_a4)
		if _tuner_panel != null:
			_tuner_panel.set_a4_reference(saved_a4)
		_midi_in.set_channel_filter(int(d.get("midi_channel_filter", 0)))
		_midi_in.set_velocity_curve(int(d.get("midi_velocity_curve", MidiInputManager.VelocityCurve.LINEAR)))
		_midi_in.set_pitch_bend_range(float(d.get("midi_pb_range", 2.0)))
		if _midi_panel != null:
			_midi_panel.refresh_from_manager()
		_update_hint_text(false)
		_refresh_ui_state()


# =============================================================================
# LLM BRIDGE CALLBACKS (called by LlmBridge / window.SyntholiloquyLLM)
# =============================================================================

func llm_get_active_preset_meta() -> Dictionary:
	if _active_bank_idx >= 0 and _active_bank_idx < _all_bank_presets.size():
		var p: Dictionary = _all_bank_presets[_active_bank_idx]
		return {
			"index": _active_bank_idx,
			"id": str(p.get("id", "")),
			"name": str(p.get("name", "")),
			"category": str(p.get("category", "")),
			"is_user": bool(p.get("is_user", false)),
		}
	return {"index": -1, "id": "", "name": "Custom", "category": "USER", "is_user": true}


func llm_set_palette(idx: int) -> void:
	_apply_color_palette(idx, false)


func llm_sync_ui() -> void:
	_sync_all_sliders()
	_refresh_ui_state()


func llm_create_preset(preset_name: String, category: String, description: String, should_load: bool) -> Dictionary:
	var clean_name := preset_name.strip_edges().substr(0, 30)
	if clean_name.is_empty():
		clean_name = "AI Patch %d" % (_user_presets.size() + 1)
	var cat_clean := PresetBankData.normalize_category(category)
	var snap := _synth.export_patch_snapshot(clean_name, cat_clean, _accent_color)
	if not description.strip_edges().is_empty():
		snap["subtitle"] = description.strip_edges().substr(0, 72)
	_user_presets.append(snap)
	_rebuild_all_bank_presets()
	var new_idx := _all_bank_presets.size() - 1
	if should_load:
		_apply_sound_bank_by_index(new_idx, false)
	_save_user_presets()
	_refresh_ui_state()
	_show_status_toast("● AI PRESET SAVED: %s" % clean_name, 2.4, Color(0.18, 1.0, 0.78))
	return {
		"ok": true,
		"index": new_idx,
		"id": str(snap.get("id", "")),
		"name": clean_name,
		"category": cat_clean,
		"loaded": should_load,
	}


func llm_load_preset(name_or_id: Variant) -> Dictionary:
	if _all_bank_presets.is_empty():
		_rebuild_all_bank_presets()
	if name_or_id is int or name_or_id is float:
		var idx := clampi(int(round(float(name_or_id))), 0, maxi(_all_bank_presets.size() - 1, 0))
		_apply_sound_bank_by_index(idx, false)
		return {"ok": true, "preset": llm_get_active_preset_meta()}
	var q := str(name_or_id).strip_edges().to_lower()
	if q.is_empty():
		return {"ok": false, "error": "Preset name or id required"}
	var best_idx := -1
	for i in range(_all_bank_presets.size()):
		var p: Dictionary = _all_bank_presets[i]
		var pid := str(p.get("id", "")).to_lower()
		var pname := str(p.get("name", "")).to_lower()
		if pid == q or pname == q:
			best_idx = i
			break
		if best_idx == -1 and (pname.contains(q) or pid.contains(q)):
			best_idx = i
	if best_idx == -1:
		return {"ok": false, "error": "Preset not found: '%s'" % str(name_or_id)}
	_apply_sound_bank_by_index(best_idx, false)
	return {"ok": true, "preset": llm_get_active_preset_meta()}


func llm_list_presets(category_filter: String = "") -> Array:
	if _all_bank_presets.is_empty():
		_rebuild_all_bank_presets()
	var cat_q := category_filter.strip_edges().to_upper()
	var out: Array = []
	for i in range(_all_bank_presets.size()):
		var p: Dictionary = _all_bank_presets[i]
		var pcat := str(p.get("category", ""))
		if not cat_q.is_empty() and cat_q != "ALL":
			if cat_q == "USER":
				if not bool(p.get("is_user", false)):
					continue
			elif pcat.to_upper() != cat_q:
				continue
		out.append({
			"index": i,
			"id": str(p.get("id", "")),
			"name": str(p.get("name", "")),
			"category": pcat,
			"subtitle": str(p.get("subtitle", "")),
			"is_user": bool(p.get("is_user", false)),
		})
	return out

