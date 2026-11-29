<?php
// Invoked by WP-CLI with plugins enabled. Never deployed as a web endpoint.
if (!defined('ABSPATH') || !did_action('init')) {
    WP_CLI::error('WordPress init did not complete.');
}
WP_CLI::success('WordPress bootstrap completed.');
