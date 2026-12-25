<?php
declare(strict_types=1);

/** ほかのノードへ渡すメッセージを作って流す。外側は JSON、application と集計の payload は直列化した形。 */
final class Relay
{
    public static function deliver(AppRef $app, string $channel, mixed $data): string
    {
        $id = bin2hex(random_bytes(16));
        self::send('message', $app, ['id' => $id, 'channel' => $channel, 'data' => $data]);
        return $id;
    }

    public static function askMetrics(AppRef $app, MetricKind $kind): string
    {
        $key = bin2hex(random_bytes(16));
        self::send('metrics', $app, serialize(new MetricRequest($key, $kind)));
        return $key;
    }

    public static function answerMetrics(AppRef $app, string $key, int $value): void
    {
        self::send('metrics-reply', $app, ['key' => $key, 'node' => getenv('NODE_NAME'), 'value' => $value]);
    }

    private static function send(string $type, AppRef $app, mixed $payload): void
    {
        Broker::connect()->publish(json_encode(
            ['type' => $type, 'application' => serialize($app), 'payload' => $payload],
            JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE,
        ));
    }
}
