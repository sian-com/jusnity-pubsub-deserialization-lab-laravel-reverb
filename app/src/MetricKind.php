<?php
declare(strict_types=1);

enum MetricKind: string
{
    case Deliveries = 'deliveries'; // 届いた配信の数
    case Channels = 'channels';     // 配信のあったチャネルの数
}
