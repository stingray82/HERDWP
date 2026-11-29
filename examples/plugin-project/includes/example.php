<?php
if (!defined('ABSPATH')) { exit; }
add_action('admin_notices', function () { echo '<div class="notice notice-info"><p>HerdWP example plugin loaded.</p></div>'; });
function herdwp_example_value() { return 'ready'; }
