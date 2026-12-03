<?php
// Local database provisioning only. No web endpoint is needed.
try {
    $input = stream_get_contents(STDIN);
    if (str_starts_with($input, "\xEF\xBB\xBF")) {
        $input = substr($input, 3);
    }
    $c = json_decode($input, true, 512, JSON_THROW_ON_ERROR);
    if ($c['host'] !== '127.0.0.1' || !preg_match('/^wp_[a-z0-9_]{1,61}$/D', $c['name'])) {
        throw new RuntimeException('Invalid local database configuration.');
    }
    mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);
    $db = new mysqli($c['host'], $c['user'], $c['password'], '', (int)$c['port']);
    if ($c['mode'] === 'ping') { echo 'Database connection OK; server: ' . $db->server_info . PHP_EOL; exit(0); }
    $q = $db->prepare('SELECT SCHEMA_NAME FROM INFORMATION_SCHEMA.SCHEMATA WHERE SCHEMA_NAME = ?');
    $q->bind_param('s', $c['name']);
    $q->execute();
    $q->store_result();
    if ($q->num_rows && $c['mode'] !== 'drop') { throw new RuntimeException('Database already exists; refusing to reuse it.'); }
    $q->close();
    if ($c['mode'] === 'drop') {
        $db->query('DROP DATABASE `' . $c['name'] . '`');
    } elseif ($c['mode'] === 'create') {
        $db->query('CREATE DATABASE `' . $c['name'] . '` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci');
    } elseif ($c['mode'] !== 'check') { throw new RuntimeException('Invalid operation.'); }
    echo "Database {$c['mode']} OK\n";
} catch (Throwable $e) {
    fwrite(STDERR, $e->getMessage() . PHP_EOL);
    exit(1);
}
