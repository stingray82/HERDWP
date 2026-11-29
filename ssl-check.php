<?php
if (!defined('WP_CLI') || !WP_CLI || wp_get_environment_type() !== 'local') { exit(1); }
$url = $args[0] ?? '';
$response = wp_remote_get($url . '/?rest_route=/', ['sslverify' => true, 'redirection' => 0, 'timeout' => 20]);
if (is_wp_error($response)) { WP_CLI::error($response->get_error_message()); }
if (wp_remote_retrieve_response_code($response) !== 200 || !is_array(json_decode(wp_remote_retrieve_body($response), true))) { WP_CLI::error('Peer REST index did not return JSON HTTP 200.'); }
WP_CLI::success('Verified HTTPS REST connection to ' . $url);
