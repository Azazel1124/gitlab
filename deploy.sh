#!/bin/bash
set -euo pipefail

echo "Запуск деплоя Flask-приложения"

# Базовые пути
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Путь к директории с приложением (можно изменить при необходимости)
# По умолчанию: директория app на уровень выше от k8s
APP_DIR="${SCRIPT_DIR}/../app"
# Путь к SQL файлу структуры базы данных (можно изменить при необходимости)
SQL_FILE="${APP_DIR}/Database-postgresql.sql"

# Переменные
NAMESPACE="app"
APP_NAME="number-guesser"
IMAGE_NAME="${APP_NAME}:latest"
POSTGRES_RELEASE="postgres"

# Учётные данные БД (меняйте здесь при необходимости)
DB_USER="postgres"
DB_PASS="postgres123"

# 1. Создать namespace (если не существует)
echo "1. Создание namespace $NAMESPACE..."
kubectl create namespace $NAMESPACE 2>/dev/null || echo "   Namespace уже существует"

# 2. Установить PostgreSQL (если не установлен)
echo "2. Проверка PostgreSQL..."
if ! kubectl get statefulset postgres-postgresql -n $NAMESPACE &>/dev/null; then
    echo "   Установка PostgreSQL через Helm..."
    helm repo add bitnami https://charts.bitnami.com/bitnami 2>/dev/null || true
    helm repo update
    
    helm install $POSTGRES_RELEASE bitnami/postgresql \
        --namespace $NAMESPACE \
        --set auth.postgresPassword="$DB_PASS" \
        --set auth.database=project1_db \
        --set persistence.enabled=false \
        --wait --timeout 300s 2>/dev/null || echo "   PostgreSQL уже установлен"
    
    echo "   PostgreSQL готов"
else
    echo "   PostgreSQL уже установлен"
fi

# 3. Создать Secret с паролем БД (если не существует)
echo "3. Создание Secret для БД..."
kubectl create secret generic db-secret \
    --from-literal=username="$DB_USER" \
    --from-literal=password="$DB_PASS" \
    -n $NAMESPACE 2>/dev/null || echo "   Secret уже существует"

# 4. Подождать, пока PostgreSQL будет готов
echo "4. Ожидание готовности PostgreSQL..."
kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=postgresql -n $NAMESPACE --timeout=300s 2>/dev/null || true

# 5. Сборка Docker образа локально
echo "5. Сборка Docker образа локально..."
cd "$APP_DIR"
docker build -t "$IMAGE_NAME" -f dockerfile .

# Загрузка образа в кластер (для локальных кластеров)
echo "   Загрузка образа в кластер..."
if command -v kind &> /dev/null; then
    kind load docker-image "$IMAGE_NAME"
elif command -v minikube &> /dev/null; then
    minikube image load "$IMAGE_NAME"
elif command -v k3s &> /dev/null || [ -f /usr/local/bin/k3s ] || [ -f /usr/bin/k3s ] || kubectl get nodes 2>/dev/null | grep -q k3s; then
    # Сохраняем образ в tar
    docker save "$IMAGE_NAME" -o "/tmp/${APP_NAME}.tar"
    
    # Пробуем разные способы импорта в k3s
    if command -v k3s &> /dev/null; then
        sudo k3s ctr images import "/tmp/${APP_NAME}.tar"
        rm -f "/tmp/${APP_NAME}.tar"
    elif command -v ctr &> /dev/null; then
        sudo ctr -n=k8s.io images import "/tmp/${APP_NAME}.tar"
        rm -f "/tmp/${APP_NAME}.tar"
    else
        echo "Ошибка: не найден ctr или k3s для импорта образа"
        exit 1
    fi
    echo "   Образ успешно загружен в k3s"
else
    echo "Ошибка: не найден способ загрузки образа в кластер"
    exit 1
fi

# 6. Применение манифеста с заменой __IMAGE__
echo "6. Применение манифеста приложения..."
cd "$SCRIPT_DIR"
sed "s|__IMAGE__|${IMAGE_NAME}|g" flask-app.yaml | kubectl apply -f -

# 7. Инициализировать БД (если скрипт существует)
echo "7. Инициализация базы данных..."
if [ -f "init-db.sh" ]; then
    chmod +x init-db.sh 2>/dev/null || true
    # Передаём путь к SQL файлу через переменную окружения
    SQL_FILE="$SQL_FILE" ./init-db.sh 2>/dev/null || echo "   Предупреждение: не удалось инициализировать БД (возможно уже инициализирована)"
else
    echo "   Скрипт init-db.sh не найден, пропускаем инициализацию"
fi

echo ""
echo "=== Успешно развернуто! ==="
echo "Проверить статус:"
echo "  kubectl get pods -n $NAMESPACE"
echo ""
echo "Приложение доступно через Traefik на:"
echo "  http://10.0.2.15/"