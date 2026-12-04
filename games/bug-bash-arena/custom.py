# Godot 4.7.2 özel web şablonu için SCons profili (T-05a).
# Kullanım (Godot kaynak klasöründe, emsdk 4.0.11 aktifken):
#   scons platform=web target=template_release threads=no dlink_enabled=no \
#         optimize=size lto=full production=yes profile=<repo>/games/bug-bash-arena/custom.py
# Oyun: Compatibility (WebGL2) 3D, GDScript, grid tabanlı özel mantık (fizik motoru YOK, CODE_CONTRACT §1),
# import edilmiş GLB/WebP/OGG (çalışma zamanında glTF/FBX/KTX ayrıştırıcısı gerekmez).

# --- Çıkarılanlar (çalışma zamanında kullanılmaz) ---
module_csg_enabled = "no"
module_gridmap_enabled = "no"
module_fbx_enabled = "no"
module_gltf_enabled = "no"            # GLB'ler editörde import edilir, .pck'ta .scn/.res olarak gelir
module_lightmapper_rd_enabled = "no"
module_navigation_2d_enabled = "no"
module_navigation_3d_enabled = "no"
module_openxr_enabled = "no"
module_webxr_enabled = "no"
module_mobile_vr_enabled = "no"
module_multiplayer_enabled = "no"     # v1.1 çevrimiçi kendi lockstep protokolü (docs/NETWORK.md), MultiplayerAPI gerekmez
module_enet_enabled = "no"
module_websocket_enabled = "yes"   # T-54: çevrimiçi lobi (tarayıcı WebSocket köprüsü; TLS tarayıcıda)
module_webrtc_enabled = "yes"     # T-71: P2P ev sahibi modu (tarayıcı RTCPeerConnection köprüsü; yerel kütüphane yok)
module_upnp_enabled = "no"
module_mbedtls_enabled = "no"
module_jsonrpc_enabled = "no"
module_theora_enabled = "no"
module_camera_enabled = "no"
module_raycast_enabled = "no"
module_vhacd_enabled = "no"
module_xatlas_unwrap_enabled = "no"
module_objectdb_profiler_enabled = "no"
module_text_server_adv_enabled = "no"  # HarfBuzz/ICU yok; text_server_fb yeter (Latin + Türkçe)
module_text_server_fb_enabled = "yes"
module_godot_physics_3d_enabled = "no"
module_godot_physics_2d_enabled = "no"
module_jolt_physics_enabled = "no"
module_tga_enabled = "no"
module_dds_enabled = "no"
module_hdr_enabled = "no"
module_bmp_enabled = "no"
module_mp3_enabled = "no"             # ses OGG
module_ktx_enabled = "no"
module_tinyexr_enabled = "no"
module_basis_universal_enabled = "no"
module_interactive_music_enabled = "no"
disable_xr = "yes"
deprecated = "no"

# --- 2. tur (ilk derleme 27,7 MiB ile 25 MiB sınırının üstünde kaldı) ---
disable_physics_2d = "yes"
disable_physics_3d = "yes"            # CODE_CONTRACT §1: fizik motoru kullanılmıyor
disable_navigation_2d = "yes"
disable_navigation_3d = "yes"
minizip = "no"
module_zip_enabled = "no"
module_astcenc_enabled = "no"
module_cvtt_enabled = "no"
module_etcpak_enabled = "no"
module_betsy_enabled = "no"
module_meshoptimizer_enabled = "no"
module_msdfgen_enabled = "no"
# brotli KAPATILMAZ: Godot gömülü varsayılan fontu WOFF2, açmak için brotli şart (kapalıyken tüm metin tofu kutu çıktı).
