#!/bin/bash
set -e

echo "=== Полная очистка GitLab из кластера ==="

# 1. Удалить Helm релиз (если существует)
echo "1. Удаление Helm релиза..."
helm uninstall gitlab -n gitlab 2>/dev/null || echo "   Helm релиз не найден или уже удален"

# 2. Удалить все ресурсы в namespace gitlab
echo "2. Удаление всех ресурсов в namespace gitlab..."
kubectl delete all --all -n gitlab 2>/dev/null || echo "   Ресурсы не найдены"
kubectl delete jobs --all -n gitlab 2>/dev/null || echo "   Jobs не найдены"
kubectl delete pvc --all -n gitlab 2>/dev/null || echo "   PVC не найдены"
kubectl delete secrets --all -n gitlab 2>/dev/null || echo "   Secrets не найдены"
kubectl delete configmaps --all -n gitlab 2>/dev/null || echo "   ConfigMaps не найдены"

# 3. Удалить namespace gitlab (удалит всё внутри)
echo "3. Удаление namespace gitlab..."
kubectl delete namespace gitlab 2>/dev/null || echo "   Namespace не найден"

# 4. Подождать, пока namespace удалится
echo "4. Ожидание удаления namespace..."
sleep 5

# 5. Создать namespace заново
echo "5. Создание чистого namespace gitlab..."
kubectl create namespace gitlab 2>/dev/null || echo "   Namespace уже существует"

# 6. Проверить, что всё очищено
echo ""
echo "=== Проверка очистки ==="
echo "Оставшиеся ресурсы в namespace gitlab:"
kubectl get all -n gitlab 2>/dev/null || echo "   Namespace пуст или не существует"

echo ""
echo "=== Очистка завершена! ==="
echo "Теперь можно установить GitLab заново:"
echo "  helm install gitlab gitlab/gitlab \\"
echo "    --namespace gitlab \\"
echo "    --values gitlab-values.yaml \\"
echo "    --timeout 1800s"
