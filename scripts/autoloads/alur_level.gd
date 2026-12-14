extends Node
## AlurLevel (Autoload) — alur layar setelah Host / Join.
##
##   Main menu ── BUAT GAME ──> Pilih Level (host) ──> Level 1 / Level 2
##             └─ GABUNG GAME ─> Menunggu host ─────> ikut level pilihan host
##   Selesai level ── PILIH LEVEL ──> Pilih Level (host) + Menunggu host (teman)
##                 └─ MENU UTAMA ──> main menu (koneksi diputus)
##
## Host yang memutuskan level. Client hanya mengikuti lewat RPC di node
## autoload ini. Path node autoload (/root/AlurLevel) sama di kedua PC,
## jadi RPC tetap sampai walau scene yang sedang terbuka di kedua PC
## berbeda (misalnya host di Pilih Level, teman di Menunggu host).
##
## Level 1 diawali cerita (story_intro.tscn), Level 2 langsung main.
## Teman yang join saat host sudah di dalam level langsung dibawa ke
## level itu tanpa cerita (level akan mengirim state penuh lewat sync).

const SCENE_MENU_UTAMA: String = "res://scenes/main_menu.tscn"
const SCENE_PILIH_LEVEL: String = "res://scenes/menu/pilih_level.tscn"
const SCENE_MENUNGGU_HOST: String = "res://scenes/menu/menunggu_host.tscn"
const SCENE_CERITA: String = "res://scenes/story_intro.tscn"
const SCENE_LEVEL: Dictionary = {
	"level_1": "res://scenes/level_1.tscn",
	"level_2": "res://scenes/level2/level_2.tscn",
}
const NAMA_LEVEL: Dictionary = {
	"level_1": "LEVEL 1 LANTAI KANTOR",
	"level_2": "LEVEL 2 LOBI GELAP",
}
## Jeda kecil di PC teman sebelum pindah scene, supaya tulisan
## "Host memilih LEVEL ..." sempat terbaca.
const JEDA_PINDAH_CLIENT: float = 0.6

## Client: jawaban status dari host sudah datang (level aktif + progres).
signal status_host_diterima(level_id: String)
## Client: host baru saja memilih level.
signal level_dipilih_host(level_id: String)
## Menu pause: jeda dimulai / selesai. oleh = 1 (P1, host) atau 2 (P2, teman).
signal jeda_berubah(jeda: bool, oleh: int)

## Level yang sedang dimainkan host ("" = sedang di layar menu).
var level_aktif: String = ""
## Client: salinan progres host (lihat GameProgress.ringkasan()).
var progres_host: Dictionary = {}
## Client: IP host yang dipakai saat Join (untuk label Dymo).
var ip_host: String = ""
## Pesan sekali tampil di main menu (misalnya "Host keluar dari game").
var pesan_menu: String = ""
## true kalau main menu dibuka langsung dari akhir intro sinematik
## (scenes/menu/intro.tscn). Main menu lalu tampil dalam mode "sambungan":
## judul muncul dari gelap, kartu lembur keluar dari mesin absen, baru
## tombol-tombolnya. Dibaca sekali lalu dikembalikan ke false oleh main menu.
var dari_intro: bool = false
## Menu pause: true selama game dijeda (get_tree().paused di kedua PC).
var jeda_aktif: bool = false
## Siapa yang menjeda: 1 = P1 (host), 2 = P2 (teman), 0 = tidak dijeda.
var jeda_oleh: int = 0
## Client: host keluar lewat menu pause (bukan koneksi hilang), supaya panel
## di PC teman bertuliskan HOST KELUAR DARI GAME.
var host_keluar_sengaja: bool = false


func _ready() -> void:
	# RPC jeda dan hitungan waktu di sini tetap jalan saat game dijeda.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Koneksi putus saat dijeda: jeda dilepas dulu supaya panel koneksi putus
	# bisa diklik dan hitung mundur ke main menu berjalan. Terhubung lebih
	# dulu dari level, jadi jalan sebelum level menampilkan panelnya.
	NetworkManager.peer_left.connect(func(_id: int) -> void: lepas_jeda())
	NetworkManager.host_disconnected.connect(lepas_jeda)


# ----------------------------------------------------------------- host ---
## Host / solo: buka layar Pilih Level.
func ke_pilih_level() -> void:
	lepas_jeda()
	level_aktif = ""
	get_tree().change_scene_to_file(SCENE_PILIH_LEVEL)


## Host / solo: mulai level yang dipilih. Teman ikut pindah lewat RPC.
func mulai_level(level_id: String) -> void:
	if not SCENE_LEVEL.has(level_id):
		push_warning("[AlurLevel] level tidak dikenal: %s" % level_id)
		return
	level_aktif = level_id
	if NetworkManager.mode == NetworkManager.Mode.HOST:
		rpc("_mulai_level_rpc", level_id)
	_pindah_ke_level(level_id, true)


## Host (dari panel hasil): kembali ke Pilih Level tanpa memutus koneksi.
## Teman dibawa ke layar Menunggu host.
func kembali_ke_pilih_level() -> void:
	lepas_jeda()
	level_aktif = ""
	if NetworkManager.mode == NetworkManager.Mode.HOST:
		rpc("_ke_menunggu_rpc", GameProgress.ringkasan())
	get_tree().change_scene_to_file(SCENE_PILIH_LEVEL)


# --------------------------------------------------------------- client ---
## Client: pindah ke layar Menunggu host (dipanggil main menu setelah
## berhasil tersambung).
func ke_menunggu_host(ip: String) -> void:
	ip_host = ip.strip_edges()
	level_aktif = ""
	progres_host = {}
	get_tree().change_scene_to_file(SCENE_MENUNGGU_HOST)


## Client: tanya host sedang di mana (dipanggil layar Menunggu host,
## diulang tiap detik sampai dijawab).
func minta_status() -> void:
	if NetworkManager.mode != NetworkManager.Mode.CLIENT:
		return
	rpc_id(1, "_minta_status_rpc")


# --------------------------------------------------------------- semua ---
## Putus koneksi lalu kembali ke main menu. pesan (opsional) ditampilkan
## sekali di main menu.
func ke_menu_utama(pesan: String = "") -> void:
	lepas_jeda()
	host_keluar_sengaja = false
	NetworkManager.disconnect_all()
	level_aktif = ""
	progres_host = {}
	pesan_menu = pesan
	get_tree().change_scene_to_file(SCENE_MENU_UTAMA)


## Main menu mengambil pesan sekali tampil lalu mengosongkannya.
func ambil_pesan_menu() -> String:
	var p: String = pesan_menu
	pesan_menu = ""
	return p


## Progres yang ditampilkan di kartu lembur: di PC teman ikut progres host
## (kalau sudah diterima), selain itu progres PC ini sendiri.
func progres_tampil() -> Dictionary:
	if NetworkManager.mode == NetworkManager.Mode.CLIENT and not progres_host.is_empty():
		return progres_host
	return GameProgress.ringkasan()


func nama_level(level_id: String) -> String:
	return String(NAMA_LEVEL.get(level_id, level_id.to_upper()))


func _pindah_ke_level(level_id: String, pakai_cerita: bool) -> void:
	lepas_jeda()
	host_keluar_sengaja = false
	if level_id == "level_1" and pakai_cerita:
		get_tree().change_scene_to_file(SCENE_CERITA)
	else:
		get_tree().change_scene_to_file(String(SCENE_LEVEL[level_id]))


func _di_layar_menunggu() -> bool:
	var scene: Node = get_tree().current_scene
	return scene != null and scene.scene_file_path == SCENE_MENUNGGU_HOST


# ----------------------------------------------------------- menu pause ---
## P1 = host (dan solo), P2 = teman.
func nomor_pemain_lokal() -> int:
	return 2 if NetworkManager.mode == NetworkManager.Mode.CLIENT else 1


## Menu pause: jeda (true) atau lanjutkan (false) di kedua PC. Siapa saja
## boleh menjeda dan siapa saja boleh melanjutkan.
func minta_jeda(jeda: bool) -> void:
	var oleh: int = nomor_pemain_lokal()
	if NetworkManager.is_networked():
		rpc("_jeda_rpc", jeda, oleh)
	_terapkan_jeda(jeda, oleh)


## Lepas jeda di PC ini saja (tanpa RPC). Dipanggil sebelum pindah scene,
## saat koneksi putus, dan saat level ditutup.
func lepas_jeda() -> void:
	if not jeda_aktif and not get_tree().paused:
		return
	_terapkan_jeda(false, 0)


## Menu pause: MENU UTAMA. Host memberi tahu teman dulu (di PC teman muncul
## HOST KELUAR DARI GAME), menunggu sebentar supaya pesannya terkirim, baru
## memutus koneksi. Teman yang keluar: host melihat panel TEMAN TERPUTUS.
func keluar_dari_jeda() -> void:
	if NetworkManager.mode == NetworkManager.Mode.HOST and NetworkManager.is_networked():
		rpc("_host_keluar_rpc")
		await get_tree().create_timer(0.2).timeout
	ke_menu_utama()


func _terapkan_jeda(jeda: bool, oleh: int) -> void:
	# Jeda hanya berlaku di dalam level (bukan di menu atau layar tunggu).
	if jeda and get_tree().get_first_node_in_group("LevelManager") == null:
		return
	jeda_aktif = jeda
	jeda_oleh = oleh if jeda else 0
	get_tree().paused = jeda
	jeda_berubah.emit(jeda, jeda_oleh)


# ------------------------------------------------------------------ RPC ---
@rpc("any_peer", "call_remote", "reliable")
func _jeda_rpc(jeda: bool, oleh: int) -> void:
	_terapkan_jeda(jeda, oleh)


@rpc("authority", "call_remote", "reliable")
func _host_keluar_rpc() -> void:
	host_keluar_sengaja = true


@rpc("any_peer", "call_remote", "reliable")
func _minta_status_rpc() -> void:
	if NetworkManager.mode != NetworkManager.Mode.HOST:
		return
	var pengirim: int = multiplayer.get_remote_sender_id()
	rpc_id(pengirim, "_status_rpc", level_aktif, GameProgress.ringkasan())


@rpc("authority", "call_remote", "reliable")
func _status_rpc(level_id: String, progres: Dictionary) -> void:
	progres_host = progres
	level_aktif = level_id
	status_host_diterima.emit(level_id)
	# Join saat host sudah di dalam level: langsung masuk, tanpa cerita.
	if level_id != "" and SCENE_LEVEL.has(level_id) and _di_layar_menunggu():
		_pindah_ke_level(level_id, false)


@rpc("authority", "call_remote", "reliable")
func _mulai_level_rpc(level_id: String) -> void:
	if not SCENE_LEVEL.has(level_id):
		return
	level_aktif = level_id
	level_dipilih_host.emit(level_id)
	await get_tree().create_timer(JEDA_PINDAH_CLIENT).timeout
	# Bisa saja koneksi putus selama jeda: jangan masuk level sendirian.
	if NetworkManager.mode != NetworkManager.Mode.CLIENT or level_aktif != level_id:
		return
	_pindah_ke_level(level_id, true)


@rpc("authority", "call_remote", "reliable")
func _ke_menunggu_rpc(progres: Dictionary) -> void:
	level_aktif = ""
	progres_host = progres
	get_tree().change_scene_to_file(SCENE_MENUNGGU_HOST)
