#!/bin/bash
# Скрипт для инициализации базы данных PostgreSQL в Kubernetes

set -e

# Определяем директорию скрипта
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Путь к SQL файлу (можно передать через переменную окружения SQL_FILE)
SQL_FILE="${SQL_FILE:-${SCRIPT_DIR}/../app/Database-postgresql.sql}"

echo "Инициализация базы данных project1_db..."

# Проверяем наличие SQL файла
if [ ! -f "$SQL_FILE" ]; then
    echo "Ошибка: SQL файл не найден: $SQL_FILE"
    exit 1
fi

# Получаем пароль из секрета
echo "Получение пароля из секрета..."
DB_PASS=$(kubectl get secret db-secret -n app -o jsonpath='{.data.password}' 2>/dev/null | base64 -d)
if [ -z "$DB_PASS" ]; then
    echo "Ошибка: не удалось получить пароль из секрета db-secret"
    echo "Попробуйте создать секрет или передать пароль вручную"
    exit 1
fi

# Подключаемся к PostgreSQL и создаем базу данных
echo "Создание базы данных project1_db..."
kubectl exec -n app postgres-postgresql-0 -- env PGPASSWORD="$DB_PASS" psql -U postgres -c "CREATE DATABASE project1_db;" 2>/dev/null || echo "База данных уже существует, продолжаем..."

# Выполняем SQL скрипт для создания таблиц
echo "Создание таблиц из файла: $SQL_FILE"
kubectl exec -i -n app postgres-postgresql-0 -- env PGPASSWORD="$DB_PASS" psql -U postgres -d project1_db < "$SQL_FILE"

echo "База данных успешно инициализирована!"
echo "Проверка созданных таблиц:"
kubectl exec -n app postgres-postgresql-0 -- env PGPASSWORD="$DB_PASS" psql -U postgres -d project1_db -c "\dt"
