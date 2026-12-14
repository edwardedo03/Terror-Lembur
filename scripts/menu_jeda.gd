class_name MenuJeda
extends CanvasLayer
## MENU PAUSE (Esc atau P) untuk Level 1 dan Level 2, dibangun dari kode
## dengan gaya menu (GayaMenu).
##
## - Jeda berlaku di KEDUA PC: siapa pun yang menekan Esc, game di PC host dan
##   PC teman sama-sama berhenti (get_tree().paused, lewat RPC di AlurLevel).
##   Siapa pun boleh melanjutkan.
## - Kiri : judul JEDA, siapa yang menjeda, tombol LANJUTKAN, KONTROL,
##          MENU UTAMA (minta konfirmasi sekali lagi).
## - Kanan: panduan singkat level ini. Level 2 punya bagian khusus senter
##          untuk memancing Satpam.
## - Esc tidak membuka menu ini saat tugas, peta, denah, atau layar komputer
##   terbuka (Esc di sana untuk membatalkan atau menutup), lihat
##   bisa_dijeda() di level_1.gd dan level_2.gd.
##
## Node ini PROCESS_MODE_ALWAYS supaya tetap menerima tombol saat game dijeda.
## CanvasLayer 24: di atas HUD dan minigame (20), di bawah panel hasil (25)
## dan panel koneksi putus (26).

const LAYER_JEDA: int = 24
const LAMA_KONFIRMASI: float = 4.0

## Isi panduan per level. "senter" kosong = tidak ada bagian senter.
const PANDUAN: Dictionary = {
	"level_1": {
		"nama": "LEVEL 1  LANTAI KANTOR",
		"umum": [
			"Selesaikan 10 tugas, lalu kabur berdua lewat Lobby.",
			"Beberapa tugas harus dikerjakan berdua di alat yang sama.",
			"Lari (Shift) itu berisik, sosok itu bisa mendengarnya.",
			"Dikejar? Masuk ke tempat sembunyi terdekat (E).",
			"Pintu berhuruf butuh kunci dengan huruf yang sama.",
			"Peta kantor cuma bisa dibuka di Gudang (M).",
			"Teman tertangkap? Ambil Item Bangkit, lalu tahan E di kurungan.",
		],
		"senter": [],
	},
	"level_2": {
		"nama": "LEVEL 2  LOBI GELAP",
		"umum": [
			"Bertahan sampai 05.00, lalu kabur berdua lewat pintu kaca.",
			"Nyalakan komputer security supaya jam berjalan.",
			"Cas HP di titik cas: diam 10 detik di colokan.",
			"Berdekatan dengan temanmu = Satpam tidak bisa menangkap.",
		],
		"senter": [
			"Menerangi 7 tile ke depan. Baterai penuh habis sekitar 6 detik.",
			"Temanmu dikejar Satpam? Nyalakan senter, dari jarak berapa pun. Satpam berbalik mengejarmu.",
			"Satpam hanya mengejarmu selama senternya menyala.",
			"Matikan senter: Satpam kehilangan jejak 4 detik dan tidak bisa menangkap siapa pun. Saatnya kabur.",
		],
	},
}

var level_id: String = "level_1"

var _akar: Control = null
var _status: GayaMenu.StatusTitik = null
var _tombol_lanjut: GayaMenu.TombolMenu = null
var _tombol_kontrol: GayaMenu.TombolMenu = null
var _tombol_menu: GayaMenu.TombolMenu = null
var _kontrol: GayaMenu.PanelKontrol = null
var _konfirmasi: float = 0.0


func _ready() -> void:
	layer = LAYER_JEDA
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_bangun()
	AlurLevel.jeda_berubah.connect(_on_jeda_berubah)
	if AlurLevel.jeda_aktif:
		_on_jeda_berubah(true, AlurLevel.jeda_oleh)


func _exit_tree() -> void:
	# Level ditutup saat masih dijeda: jangan sampai scene berikutnya ikut beku.
	if AlurLevel.jeda_aktif:
		AlurLevel.lepas_jeda()


func _process(delta: float) -> void:
	if _konfirmasi > 0.0:
		_konfirmasi -= delta
		if _konfirmasi <= 0.0:
			_batal_konfirmasi()


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode != KEY_ESCAPE and k.keycode != KEY_P:
		return
	if visible:
		if _kontrol.visible:
			return  # Esc menutup panel KONTROL dulu (diurus PanelKontrol)
		get_viewport().set_input_as_handled()
		if _konfirmasi > 0.0 and k.keycode == KEY_ESCAPE:
			_batal_konfirmasi()
			return
		AlurLevel.minta_jeda(false)
		return
	var level: Node = get_tree().get_first_node_in_group("LevelManager")
	if level == null or not level.has_method("bisa_dijeda") or not level.bisa_dijeda():
		return
	get_viewport().set_input_as_handled()
	AlurLevel.minta_jeda(true)


## Untuk smoke test dan tombol: apakah menu pause sedang tampil.
func is_tampil() -> bool:
	return visible


func _on_jeda_berubah(jeda: bool, oleh: int) -> void:
	visible = jeda
	_batal_konfirmasi()
	if not jeda:
		_kontrol.visible = false
		return
	if NetworkManager.is_networked():
		var kamu: String = " (kamu)" if oleh == AlurLevel.nomor_pemain_lokal() else ""
		_status.teks = "Dijeda oleh P%d%s. Game berhenti di kedua PC." % [oleh, kamu]
	else:
		_status.teks = "Game berhenti."
	_status.queue_redraw()
	_tombol_menu.sub = _sub_menu_utama()
	_tombol_menu.queue_redraw()
	_tombol_lanjut.call_deferred("grab_focus")


func _sub_menu_utama() -> String:
	if NetworkManager.mode == NetworkManager.Mode.HOST and NetworkManager.is_networked():
		return "Kamu dan temanmu kembali ke main menu"
	if NetworkManager.mode == NetworkManager.Mode.CLIENT:
		return "Kamu keluar, host menunggu kamu join lagi"
	return "Progres level ini tidak disimpan"


func _on_lanjut() -> void:
	AlurLevel.minta_jeda(false)


func _on_kontrol() -> void:
	_batal_konfirmasi()
	_kontrol.buka()


func _on_menu() -> void:
	if _konfirmasi <= 0.0:
		# Klik pertama: minta konfirmasi supaya tidak keluar tidak sengaja.
		_konfirmasi = LAMA_KONFIRMASI
		_tombol_menu.judul = "YAKIN KE MENU UTAMA?"
		_tombol_menu.sub = "Klik sekali lagi. Progres level ini tidak disimpan"
		_tombol_menu.queue_redraw()
		return
	_tombol_menu.disabled = true
	AlurLevel.keluar_dari_jeda()


func _batal_konfirmasi() -> void:
	_konfirmasi = 0.0
	if _tombol_menu == null:
		return
	_tombol_menu.judul = "MENU UTAMA"
	_tombol_menu.sub = _sub_menu_utama()
	_tombol_menu.queue_redraw()


# ---------------------------------------------------------------- bangun ---
func _bangun() -> void:
	_akar = Control.new()
	_akar.name = "MenuJeda"
	_akar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_akar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_akar)
	var redup := ColorRect.new()
	redup.set_anchors_preset(Control.PRESET_FULL_RECT)
	redup.color = Color(0.024, 0.02, 0.031, 0.86)
	redup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_akar.add_child(redup)

	var data: Dictionary = PANDUAN.get(level_id, PANDUAN["level_1"])
	var bagian: PackedStringArray = String(data["nama"]).split("  ")
	bagian.append("DIJEDA")
	GayaMenu.baris_atas(_akar, Vector2(96, 92), bagian)
	var judul := GayaMenu.JudulBesar.new()
	judul.baris = PackedStringArray(["JEDA"])
	judul.ukuran = 128
	judul.baseline_pertama = 105.0
	judul.position = Vector2(96, 120)
	judul.size = Vector2(500, 130)
	_akar.add_child(judul)
	_status = GayaMenu.StatusTitik.new()
	_status.warna_titik = GayaMenu.AMBER
	_status.kedip = true
	_status.position = Vector2(96, 264)
	_status.size = Vector2(560, 24)
	_akar.add_child(_status)

	_tombol_lanjut = _tombol("LANJUTKAN", "Esc atau P", Vector2(96, 320))
	_tombol_lanjut.pressed.connect(_on_lanjut)
	_tombol_kontrol = _tombol("KONTROL", "Semua tombol Level 1 dan Level 2", Vector2(96, 386))
	_tombol_kontrol.pressed.connect(_on_kontrol)
	_tombol_menu = _tombol("MENU UTAMA", "", Vector2(96, 452))
	_tombol_menu.pressed.connect(_on_menu)

	_bangun_panduan(data)

	var petunjuk := GayaMenu.PetunjukTombol.new()
	petunjuk.isi = [["Esc", "lanjutkan"]]
	petunjuk.position = Vector2(96, 640)
	petunjuk.size = Vector2(1088, 26)
	_akar.add_child(petunjuk)
	GayaMenu.pasang_vinyet(_akar)

	_kontrol = GayaMenu.PanelKontrol.new()
	_kontrol.name = "PanelKontrol"
	_akar.add_child(_kontrol)
	_kontrol.ditutup.connect(func() -> void: _tombol_kontrol.grab_focus())


func _tombol(judul: String, sub: String, pos: Vector2) -> GayaMenu.TombolMenu:
	var b := GayaMenu.TombolMenu.new()
	b.judul = judul
	b.sub = sub
	b.ukuran_judul = 30
	b.baseline_judul = 33.0
	b.baseline_sub = 55.0
	b.position = pos
	b.custom_minimum_size = Vector2(440, 60)
	b.size = b.custom_minimum_size
	_akar.add_child(b)
	return b


## Kotak panduan di kanan. Level 2 punya bagian SENTER dengan keycap R.
func _bangun_panduan(data: Dictionary) -> void:
	var kotak := PanelContainer.new()
	kotak.name = "Panduan"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(GayaMenu.PANEL, 0.94)
	sb.border_color = GayaMenu.GARIS
	sb.set_border_width_all(1)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 22
	sb.content_margin_bottom = 24
	kotak.add_theme_stylebox_override("panel", sb)
	kotak.position = Vector2(680, 92)
	kotak.custom_minimum_size = Vector2(504, 0)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_akar.add_child(kotak)
	var isi := VBoxContainer.new()
	isi.add_theme_constant_override("separation", 9)
	kotak.add_child(isi)
	isi.add_child(GayaMenu.label("PANDUAN", GayaMenu.huruf(GayaMenu.F_MONO_TEBAL, 3), 13, GayaMenu.AMBER))
	isi.add_child(GayaMenu.garis_rambut())
	for t: String in data["umum"]:
		isi.add_child(_baris_tip(t, GayaMenu.MUTED))
	var senter: Array = data["senter"]
	if senter.is_empty():
		return
	var jarak := Control.new()
	jarak.custom_minimum_size = Vector2(0, 6)
	isi.add_child(jarak)
	var kepala := HBoxContainer.new()
	kepala.add_theme_constant_override("separation", 10)
	var tombol_r := GayaMenu.DeretTombol.new()
	tombol_r.tombol = PackedStringArray(["R"])
	tombol_r.custom_minimum_size = Vector2(26, 26)
	kepala.add_child(tombol_r)
	var judul_senter: Label = GayaMenu.label("SENTER MEMANCING SATPAM", GayaMenu.huruf(GayaMenu.F_MONO_TEBAL, 3), 13, GayaMenu.AMBER)
	judul_senter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kepala.add_child(judul_senter)
	isi.add_child(kepala)
	isi.add_child(GayaMenu.garis_rambut())
	for t: String in senter:
		isi.add_child(_baris_tip(t, GayaMenu.AMBER))


func _baris_tip(teks: String, warna_titik: Color) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var titik := _Titik.new()
	titik.warna = warna_titik
	h.add_child(titik)
	var l: Label = GayaMenu.label(teks, GayaMenu.mono(), 14, GayaMenu.SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(430, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


## Penanda kotak kecil di depan tiap baris panduan.
class _Titik extends Control:
	var warna: Color = GayaMenu.MUTED

	func _init() -> void:
		custom_minimum_size = Vector2(8, 18)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(0.0, 7.0, 6.0, 6.0), warna)
