<?php
// src/ のクラスは、名前と同じファイルから自動で読み込む
declare(strict_types=1);

const DATA_DIR = __DIR__ . '/../data';

spl_autoload_register(static function (string $class): void {
    $file = __DIR__ . '/' . $class . '.php';
    if (preg_match('/^[A-Za-z0-9_]+$/', $class) && is_file($file)) {
        require $file;
    }
});
