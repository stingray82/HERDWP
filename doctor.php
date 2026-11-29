<?php
echo PHP_VERSION, PHP_EOL, PHP_BINARY, PHP_EOL, php_ini_loaded_file(), PHP_EOL, 'mysqli: ', extension_loaded('mysqli') ? 'yes' : 'no', PHP_EOL;
