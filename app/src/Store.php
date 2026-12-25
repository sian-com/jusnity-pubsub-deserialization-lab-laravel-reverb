<?php
declare(strict_types=1);

/** このノードが受け取った配信と、集計の答えを置く場所（data/ の下のファイル）。 */
final class Store
{
    public static function addDelivery(string $app, string $id, string $channel, mixed $data): void
    {
        self::append('deliveries.jsonl', ['app' => $app, 'id' => $id, 'channel' => $channel, 'data' => $data]);
    }

    public static function deliveries(string $app): array
    {
        return array_values(array_filter(self::rows('deliveries.jsonl'), static fn (array $row) => $row['app'] === $app));
    }

    public static function saveMetric(string $key, string $node, int $value): void
    {
        self::append('metrics.jsonl', ['key' => $key, 'node' => $node, 'value' => $value]);
    }

    /** @return array<string, int> ノードの名前 => 値 */
    public static function metric(string $key): array
    {
        return array_column(array_filter(self::rows('metrics.jsonl'), static fn (array $row) => $row['key'] === $key), 'value', 'node');
    }

    private static function append(string $file, array $row): void
    {
        file_put_contents(DATA_DIR . "/$file", json_encode($row, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE) . "\n", FILE_APPEND | LOCK_EX);
    }

    private static function rows(string $file): array
    {
        $lines = is_file(DATA_DIR . "/$file") ? file(DATA_DIR . "/$file", FILE_IGNORE_NEW_LINES) : [];
        return array_map(static fn (string $line) => json_decode($line, true, flags: JSON_THROW_ON_ERROR), $lines);
    }
}
