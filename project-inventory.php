<?php
// Invoked by WP-CLI eval-file, never copied into a website.
require_once ABSPATH . 'wp-admin/includes/plugin.php';
if (is_multisite()) { WP_CLI::error('Multisite projects are not supported.'); }
$packages = [];
foreach (get_plugins() as $file => $data) {
    $slug = strpos($file, '/') === false ? $file : explode('/', $file)[0];
    $packages[] = ['kind'=>'plugin','slug'=>$slug,'entry'=>$file,'version'=>$data['Version'],'active'=>is_plugin_active($file)];
}
foreach (wp_get_themes() as $slug => $theme) {
    $packages[] = ['kind'=>'theme','slug'=>$slug,'entry'=>$slug,'version'=>$theme->get('Version'),'active'=>get_stylesheet()===$slug];
}
global $wpdb;
$locale = get_locale();
echo wp_json_encode(['format'=>1,'wordpress'=>['version'=>get_bloginfo('version'),'locale'=>$locale], 'php'=>PHP_MAJOR_VERSION.'.'.PHP_MINOR_VERSION,'database'=>['engine'=>stripos($wpdb->db_server_info(),'MariaDB')!==false?'mariadb':'mysql','version'=>$wpdb->db_server_info(),'tablePrefix'=>$wpdb->prefix], 'environment'=>['https'=>strpos(get_option('siteurl'),'https://')===0,'debug'=>defined('WP_DEBUG')&&WP_DEBUG,'permalinks'=>get_option('permalink_structure')], 'packages'=>$packages], JSON_UNESCAPED_SLASHES);
