#ifndef VEIN_MAC_H
#define VEIN_MAC_H

#include <stddef.h>
#include <stdint.h>

int64_t vein_mac_trash_item(const uint8_t *path_ptr, size_t path_len,
                            uint8_t *out_buf, size_t out_cap);
int32_t vein_mac_open_path(const uint8_t *path_ptr, size_t path_len);
int32_t vein_mac_open_with_app(const uint8_t *path_ptr, size_t path_len,
                               const uint8_t *app_ptr, size_t app_len);
int32_t vein_mac_open_in_terminal(const uint8_t *dir_ptr, size_t dir_len,
                                  const uint8_t *term_ptr, size_t term_len);
int32_t vein_mac_quick_look(const uint8_t *path_ptr, size_t path_len);
int32_t vein_mac_copy_text(const uint8_t *text_ptr, size_t text_len);
int32_t vein_mac_copy_image(const uint8_t *path_ptr, size_t path_len);
int32_t vein_mac_remove_background(const uint8_t *src_ptr, size_t src_len,
                                   const uint8_t *dst_ptr, size_t dst_len);
int32_t vein_mac_audio_toggle(const uint8_t *path_ptr, size_t path_len);
int32_t vein_mac_audio_stop(void);
int32_t vein_mac_audio_is_playing(void);
int64_t vein_mac_transcribe_audio(const uint8_t *path_ptr, size_t path_len,
                                  uint8_t *out_buf, size_t out_cap);
// Decodes an image or video (.mkv/.mp4/.mov/.webm) thumbnail into straight-alpha RGBA8.
// Writes [width, height] into out_wh (len >= 2) and returns RGBA byte length, or -1 on error.
int64_t vein_mac_decode_thumbnail(const uint8_t *path_ptr, size_t path_len,
                                  uint32_t max_dim,
                                  uint8_t *out_rgba, size_t out_cap,
                                  uint32_t *out_wh, size_t out_wh_len);
// Installs a local AppKit monitor for NSEventMaskRightMouseDown and returns 0.
int32_t vein_mac_install_right_click_monitor(void);
// Polls the last pending right-click in top-left logical window coordinates.
// Returns 1 if a click was pending (writing [x, y] and optional [shift_held] into out_xy), 0 otherwise.
int32_t vein_mac_poll_right_click(float *out_xy, size_t out_xy_len);
// Brings Vein to the foreground and focuses its visible windows.
int32_t vein_mac_activate_app(void);

int64_t vein_mac_show_context_menu(const uint8_t *spec_ptr, size_t spec_len,
                                   uint8_t *out_buf, size_t out_cap);
int32_t vein_mac_detect_app_installed(const uint8_t *app_ptr, size_t app_len);

// Returns file creation (birth) timestamp in Unix nanoseconds, or 0 if unavailable.
int64_t vein_mac_file_birthtime_ns(const uint8_t *path_ptr, size_t path_len);

// Reads EXIF / ImageIO metadata as newline-separated `key=value` lines.
int64_t vein_mac_read_image_metadata(const uint8_t *path_ptr, size_t path_len,
                                     uint8_t *out_buf, size_t out_cap);

// Computes a streaming CommonCrypto hex digest ("sha256", "sha512", "md5").
int64_t vein_mac_compute_file_hash(const uint8_t *path_ptr, size_t path_len,
                                   const uint8_t *alg_ptr, size_t alg_len,
                                   uint8_t *out_buf, size_t out_cap);

// Encodes a file (<= 16 MiB) to standard Base64 and writes it to the macOS clipboard.
int32_t vein_mac_copy_file_base64(const uint8_t *path_ptr, size_t path_len);

// On-device Vision scene/OCR/face analysis producing concise W3C/WCAG alt text.
int64_t vein_mac_generate_alt_text(const uint8_t *path_ptr, size_t path_len,
                                   uint8_t *out_buf, size_t out_cap);

// Single-pass macOS getattrlistbulk() directory listing returning tab-separated rows:
// name\tkind\tsize\tmtime_ns\tbirthtime_ns\tatime_ns\towner\tmode_octal\tmode_rwx\thidden\tappearance\n
// Returns bytes written, 0 if empty, -1 on error, or -(needed_bytes) if out_cap is too small.
int64_t vein_mac_list_dir_fast(const uint8_t *dir_ptr, size_t dir_len,
                               int32_t show_hidden,
                               uint8_t *out_buf, size_t out_cap);

// Returns volume free and total bytes in out_ft[0..2] (free, total). Returns 0 on success.
int32_t vein_mac_disk_usage(const uint8_t *path_ptr, size_t path_len,
                            uint64_t *out_ft, size_t out_ft_len);

// Async GCD thumbnail decode queue (non-blocking UI thread).
int32_t vein_mac_request_thumbnail(const uint8_t *path_ptr, size_t path_len,
                                   uint32_t max_dim);
// Pops one completed thumbnail into out_path/out_rgba and sets out_meta = [path_len, w, h, rgba_len].
// Returns 1 if popped (rgba_len == 0 means decode failed), 0 if queue empty, -1 if buffer too small.
int32_t vein_mac_poll_thumbnail(uint8_t *out_path, size_t out_path_cap,
                                uint8_t *out_rgba, size_t out_rgba_cap,
                                uint32_t *out_meta, size_t out_meta_len);

// Extended attributes (com.vein.appearance).
int64_t vein_mac_get_xattr(const uint8_t *path_ptr, size_t path_len,
                           const uint8_t *name_ptr, size_t name_len,
                           uint8_t *out_buf, size_t out_cap);
int32_t vein_mac_set_xattr(const uint8_t *path_ptr, size_t path_len,
                           const uint8_t *name_ptr, size_t name_len,
                           const uint8_t *val_ptr, size_t val_len);

// Encrypted Vault: Touch ID, PBKDF2-SHA256, CSPRNG, AES-256-CTR + HMAC-SHA256, Keychain.
int32_t vein_mac_authenticate_biometrics(const uint8_t *reason_ptr, size_t reason_len);
int64_t vein_mac_pbkdf2_derive(const uint8_t *pass_ptr, size_t pass_len,
                               const uint8_t *salt_ptr, size_t salt_len,
                               uint8_t *out_buf, size_t out_cap);
int64_t vein_mac_random_hex(uint32_t byte_count, uint8_t *out_buf, size_t out_cap);
int32_t vein_mac_vault_encrypt_file(const uint8_t *src_ptr, size_t src_len,
                                    const uint8_t *dst_ptr, size_t dst_len,
                                    const uint8_t *key_ptr, size_t key_len);
int32_t vein_mac_vault_decrypt_file(const uint8_t *src_ptr, size_t src_len,
                                    const uint8_t *dst_ptr, size_t dst_len,
                                    const uint8_t *key_ptr, size_t key_len);
int32_t vein_mac_keychain_set(const uint8_t *acct_ptr, size_t acct_len,
                              const uint8_t *val_ptr, size_t val_len);
int64_t vein_mac_keychain_get(const uint8_t *acct_ptr, size_t acct_len,
                              uint8_t *out_buf, size_t out_cap);

// Extended AppKit input polling: middle-click, live cursor pos, window under screen cursor, username.
int32_t vein_mac_poll_middle_click(float *out_xy, size_t out_xy_len);
int32_t vein_mac_cursor_pos(float *out_xy, size_t out_xy_len);
int64_t vein_mac_window_title_at_screen(float sx, float sy,
                                        uint8_t *out_buf, size_t out_cap);
int64_t vein_mac_window_title_at_screen_excluding(float sx, float sy,
                                                  const uint8_t *ex_ptr, size_t ex_len,
                                                  uint8_t *out_buf, size_t out_cap);
int32_t vein_mac_is_cursor_outside_key_window(void);
int64_t vein_mac_current_username(uint8_t *out_buf, size_t out_cap);

// Single-path metadata (lstat + getattrlist birthtime + owner username).
// Returns: "<kind>\t<size>\t<mtime_ns>\t<crtime_ns>\t<atime_ns>\t<owner>\t<octal_3digit>\t<rwx>\t<hidden_0_or_1>"
int64_t vein_mac_stat_path(const uint8_t *path_ptr, size_t path_len,
                           uint8_t *out_buf, size_t out_cap);

// Custom Open With & macOS System Default Apps (UniformTypeIdentifiers + NSWorkspace).
int32_t vein_mac_has_default_app(const uint8_t *path_ptr, size_t path_len);
int64_t vein_mac_list_installed_apps(const uint8_t *file_ptr, size_t file_len,
                                     uint8_t *out_buf, size_t out_cap);
int32_t vein_mac_set_system_default_app(const uint8_t *path_or_ext_ptr, size_t len,
                                        const uint8_t *app_ptr, size_t app_len);

// Post-Quantum Cryptography (FIPS 203 ML-KEM-1024), PBKDF2-SHA512, CSPRNG Password, Vault v2.
int64_t vein_mac_pqc_keygen(uint8_t *out_buf, size_t out_cap);
int64_t vein_mac_pqc_encap(const uint8_t *ek_hex, size_t ek_len,
                           uint8_t *out_buf, size_t out_cap);
int64_t vein_mac_pqc_decap(const uint8_t *dk_hex, size_t dk_len,
                           const uint8_t *ct_hex, size_t ct_len,
                           uint8_t *out_buf, size_t out_cap);
int64_t vein_mac_pbkdf2_sha512_derive(const uint8_t *pass_ptr, size_t pass_len,
                                      const uint8_t *salt_ptr, size_t salt_len,
                                      uint8_t *out_buf, size_t out_cap);
int64_t vein_mac_generate_password(uint32_t length, uint8_t *out_buf, size_t out_cap);
int32_t vein_mac_vault_encrypt_file_v2(const uint8_t *src_ptr, size_t src_len,
                                       const uint8_t *dst_ptr, size_t dst_len,
                                       const uint8_t *key_ptr, size_t key_len);
int32_t vein_mac_vault_decrypt_file_v2(const uint8_t *src_ptr, size_t src_len,
                                       const uint8_t *dst_ptr, size_t dst_len,
                                       const uint8_t *key_ptr, size_t key_len);

// Viewport-prioritized & cancellable async thumbnail queue.
int32_t vein_mac_set_thumbnail_viewport(const uint8_t *paths_ptr, size_t paths_len,
                                        uint32_t max_dim, uint64_t gen);

// Native PDF rendering (PDFKit / CoreGraphics).
uint64_t vein_mac_pdf_page_count(const uint8_t *path_ptr, size_t path_len);
int64_t vein_mac_render_pdf_page(const uint8_t *path_ptr, size_t path_len,
                                 uint64_t page_idx, uint32_t max_dim,
                                 uint8_t *out_rgba, size_t out_cap,
                                 uint32_t *out_wh, size_t out_wh_len);

// Video metadata, frame scrubbing & audio playback.
int64_t vein_mac_video_info(const uint8_t *path_ptr, size_t path_len,
                            uint8_t *out_buf, size_t out_cap);
int64_t vein_mac_video_decode_frame(const uint8_t *path_ptr, size_t path_len,
                                    uint64_t time_ms, uint32_t max_dim,
                                    uint8_t *out_rgba, size_t out_cap,
                                    uint32_t *out_wh, size_t out_wh_len);
int32_t vein_mac_video_audio_play(const uint8_t *path_ptr, size_t path_len, uint64_t time_ms);
int32_t vein_mac_video_audio_pause(void);
int32_t vein_mac_video_audio_stop(void);
uint64_t vein_mac_video_audio_time_ms(void);

// QuickLook fallback thumbnail & POSIX symlink creation.
int64_t vein_mac_qlmanage_thumbnail(const uint8_t *path_ptr, size_t path_len,
                                    uint32_t max_dim,
                                    uint8_t *out_rgba, size_t out_cap,
                                    uint32_t *out_wh, size_t out_wh_len);
int32_t vein_mac_create_symlink(const uint8_t *link_ptr, size_t link_len,
                                const uint8_t *target_ptr, size_t target_len);

#endif
