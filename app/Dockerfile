FROM php:8.3-cli-alpine

WORKDIR /app
COPY . .
# /app/data：受け取った配信・集計・目印の記録を置く（コンテナを作り直すと消える）
RUN chmod +x start.sh && mkdir data && chown www-data:www-data data

USER www-data
EXPOSE 8080
CMD ["./start.sh"]
