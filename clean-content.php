<?php
// Called only during a fresh HerdWP installation, before installing bundles.
if (!defined('WP_CLI') || !WP_CLI) { exit(1); }
$ids = get_posts(array(
    'post_type' => array('post', 'page'),
    'post_status' => array_keys(get_post_stati()),
    'numberposts' => -1,
    'fields' => 'ids',
    'suppress_filters' => true,
));
foreach ($ids as $id) {
    if (!wp_delete_post($id, true)) { WP_CLI::error('Could not delete sample content ID ' . $id); }
}
WP_CLI::success('Default sample posts and pages removed.');
