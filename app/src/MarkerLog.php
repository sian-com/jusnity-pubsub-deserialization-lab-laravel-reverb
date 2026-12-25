<?php
declare(strict_types=1);

/** 目印のクラスが生成されたことを1行だけ記録する。書き込む先は固定で、ほかの動きは無い。 */
final class MarkerLog
{
    public static function record(string $class, mixed $label): void
    {
        $label = is_string($label) && preg_match('/^[a-z0-9-]{1,64}$/', $label) ? $label : 'invalid-label';
        file_put_contents(DATA_DIR . '/marker.log', "$class $label\n", FILE_APPEND | LOCK_EX);
    }
}
