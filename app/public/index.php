<?php
declare(strict_types=1);

require __DIR__ . '/../src/bootstrap.php';

function answer(int $status, array $body): never
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($body, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function require_token(string $env): void
{
    $expected = (string) getenv($env);
    $given = preg_match('/^Bearer (\S+)$/', $_SERVER['HTTP_AUTHORIZATION'] ?? '', $m) ? $m[1] : '';
    if ($expected === '' || !hash_equals($expected, $given)) {
        answer(401, ['detail' => 'unauthorized']);
    }
}

function app_or_404(mixed $id): AppRef
{
    return AppRef::find($id) ?? answer(404, ['detail' => 'unknown_app']);
}

$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$route = $_SERVER['REQUEST_METHOD'] . ' ' . $path;
$body = json_decode((string) file_get_contents('php://input'), true);
$body = is_array($body) ? $body : [];

try {
    switch ($route) {
        case 'GET /ready':
            answer(200, ['service' => 'jusnity-relay-restore-lab', 'node' => getenv('NODE_NAME'), 'subscribed' => is_file(DATA_DIR . '/subscribed')]);

        case 'POST /api/events': // 配信：全ノードへ渡す
            require_token('LAB_SENDER_TOKEN');
            $app = app_or_404($body['app'] ?? null);
            if (!is_string($body['channel'] ?? null) || !preg_match('/^[a-z0-9-]{1,64}$/', $body['channel']) || !array_key_exists('data', $body)) {
                answer(422, ['detail' => 'invalid_event']);
            }
            answer(202, ['id' => Relay::deliver($app, $body['channel'], $body['data'])]);

        case 'GET /api/deliveries': // このノードに届いた配信
            require_token('LAB_OPERATOR_TOKEN');
            answer(200, ['node' => getenv('NODE_NAME'), 'items' => Store::deliveries(app_or_404($_GET['app'] ?? null)->id)]);

        case 'POST /api/metrics': // 集計の依頼：全ノードへ渡す
            require_token('LAB_OPERATOR_TOKEN');
            $kind = is_string($body['kind'] ?? null) ? MetricKind::tryFrom($body['kind']) : null;
            $app = app_or_404($body['app'] ?? null);
            if ($kind === null) {
                answer(422, ['detail' => 'invalid_kind']);
            }
            answer(202, ['key' => Relay::askMetrics($app, $kind)]);

        case 'GET /api/metrics': // 集計の答え
            require_token('LAB_OPERATOR_TOKEN');
            answer(200, ['nodes' => (object) Store::metric(is_string($_GET['key'] ?? null) ? $_GET['key'] : '')]);

        default:
            answer(404, ['detail' => 'not_found']);
    }
} catch (RuntimeException $e) {
    error_log($e->getMessage());
    answer(503, ['detail' => 'broker_unavailable']);
}
