<?php
// Trusted project test, run via WP-CLI eval-file after provisioning.
if (!function_exists('herdwp_example_value') || herdwp_example_value() !== 'ready') {
    WP_CLI::error('Example plugin function was not loaded or returned the wrong value.');
}
WP_CLI::success('Example plugin functional assertion passed.');
