<?php
declare(strict_types=1);

/** ブローカーのチャネルから届いたメッセージを、種別ごとに処理する。 */
final class IncomingHandler
{
    public function handle(string $raw): void
    {
        $event = json_decode($raw, associative: true, flags: JSON_THROW_ON_ERROR);

        // どの種別でも、先に配信先のアプリを復元する
        $application = unserialize($event['application']);

        match ($event['type'] ?? null) {
            'message' => $this->deliver($application, $event['payload']),
            'metrics' => $this->measure($application, unserialize($event['payload'])),
            'metrics-reply' => Store::saveMetric($event['payload']['key'], $event['payload']['node'], $event['payload']['value']),
            default => null,
        };
    }

    private function deliver(AppRef $app, array $payload): void
    {
        Store::addDelivery($app->id, $payload['id'], $payload['channel'], $payload['data']);
    }

    private function measure(AppRef $app, MetricRequest $request): void
    {
        $items = Store::deliveries($app->id);
        $value = match ($request->kind) {
            MetricKind::Deliveries => count($items),
            MetricKind::Channels => count(array_unique(array_column($items, 'channel'))),
        };
        Relay::answerMetrics($app, $request->key, $value);
    }
}
