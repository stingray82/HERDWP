# Bundles

A bundle is a trusted `.conf` file in `bundleDirectory`. Each line selects a package or includes another bundle. `#` starts a comment. Example:

```text
# My development bundle
include,basic-wordpress-install.conf
wp,query-monitor
theme,wp,twentytwentyfive
# plugin,file,C:\Private\my-plugin.zip
# theme,url,https://example.com/my-theme.zip
```

Use `wp,slug` or `plugin,wp,slug` for WordPress.org plugins, `theme,wp,slug` for themes, `plugin,file,path.zip` or `theme,file,path.zip` for local archives, and `plugin,url,https://...` or `theme,url,https://...` for HTTPS archives. A bare HTTPS URL is a plugin. Includes resolve within the bundle directory, and relative file paths resolve from the containing bundle. Comma-delimited fields are not CSV-quoted; avoid commas. Last selected theme is active. Bundles install and activate code; only use trusted sources.

```powershell
herdwp bundles
herdwp mydemo -Pick
herdwp mydemo2 basic-wordpress-install -NoOpen
herdwp cache warm basic-wordpress-install
```

Copy shipped bundles into a private directory before customizing them. The optional Elementor bundle references a third-party Pro Elements download; review its source and terms before selecting it. Etch is a template for your own licensed archive. No commercial ZIPs are included. Don't publish private URLs, tokens, or files you lack redistribution rights for. For precise package locking use [project manifests](../PROJECTS.md), not latest-download bundles.
