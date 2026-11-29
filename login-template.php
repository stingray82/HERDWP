<?php
// Generated local-only, single-use login. Never deploy this file.
header('Cache-Control: no-store');
header('Referrer-Policy: no-referrer');
if (time() > (int)'__EXPIRY__') { @unlink(__FILE__); http_response_code(410); exit; }
if (!in_array($_SERVER['REMOTE_ADDR'] ?? '', ['127.0.0.1','::1'], true) || empty($_SERVER['HTTPS']) || $_SERVER['HTTPS'] === 'off' || !hash_equals('__HASH__', hash('sha256', (string)($_GET['token'] ?? '')))) { http_response_code(403); exit; }
require __DIR__ . '/wp-load.php';
if (wp_get_environment_type() !== 'local') { http_response_code(403); exit; }
// Atomic exclusive claim prevents replay, including concurrent requests.
$claim = @fopen(__FILE__ . '.used', 'x');
if (!$claim) { http_response_code(410); exit; }
fclose($claim);
if (!@unlink(__FILE__)) { http_response_code(500); exit; }
@unlink(__FILE__ . '.used');
$user = get_user_by('login', base64_decode('__USER__'));
if (!$user || !user_can($user, 'manage_options')) { http_response_code(403); exit; }
wp_set_current_user($user->ID);
wp_set_auth_cookie($user->ID, false, true);
wp_safe_redirect(admin_url());
exit;
