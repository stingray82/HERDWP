<?php
/**
 * Plugin Name: HerdWP Local HTTPS Trust
 * Description: Managed local-only trust for Herd's public certificate authority.
 * Version: 1.0.0
 */
// HERDWP-MANAGED-LOCAL-HTTPS
if (!defined('ABSPATH') || wp_get_environment_type() !== 'local') { return; }
$config = json_decode(base64_decode('__HERDWP_CONFIG__'), true);
add_filter('http_request_args', static function ($args, $url) use ($config) {
    $parts = wp_parse_url($url);
    if (!is_array($parts) || ($parts['scheme'] ?? '') !== 'https' || isset($parts['user']) || isset($parts['pass']) || ($parts['port'] ?? 443) !== 443) { return $args; }
    $host = strtolower($parts['host'] ?? '');
    if (!preg_match('/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\\.' . preg_quote($config['tld'], '/') . '$/D', $host)) { return $args; }
    // Never fall back to an unverified request, even if the local CA is unavailable.
    $args['sslverify'] = true;
    // Requests may reuse a CA bundle on redirects. Do not extend local trust to another host.
    $args['redirection'] = 0;
    static $bundle = null;
    if ($bundle === null) {
        $ca = @file_get_contents($config['ca']);
        $public = @file_get_contents(ABSPATH . WPINC . '/certificates/ca-bundle.crt');
        if (!is_string($ca) || !is_string($public) || strpos($ca, 'PRIVATE KEY') !== false || !function_exists('openssl_x509_parse')) { return $args; }
        $cert = @openssl_x509_parse($ca);
        if (!$cert || strpos($cert['extensions']['basicConstraints'] ?? '', 'CA:TRUE') === false || ($cert['validFrom_time_t'] ?? PHP_INT_MAX) > time() || ($cert['validTo_time_t'] ?? 0) < time()) { return $args; }
        $temp = tempnam(sys_get_temp_dir(), 'hwp-ca-');
        if ($temp === false) { return $args; }
        $contents = $public . "\n" . $ca . "\n";
        if (file_put_contents($temp, $contents) !== strlen($contents)) { @unlink($temp); return $args; }
        $bundle = $temp;
        register_shutdown_function(static function () use ($temp) { @unlink($temp); });
    }
    $args['sslcertificates'] = $bundle;
    return $args;
}, PHP_INT_MAX, 2);
