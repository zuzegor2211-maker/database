# Инструкция: как создать репозиторий и правильно работать с Git

## 1. Первичная настройка репозитория (делает Разработчик в День 1)

1. Зайдите на **GitHub** (или **GitFlic**) и нажмите **New repository**.
   - Название: например, `db-course-project-2026`.
   - Видимость: **Private** (приватный), чтобы до защиты никто не списал, а перед защитой откроете доступ преподавателю.
   - Галочки «Add a README» / «Add .gitignore» **НЕ ставьте** (они уже есть в этом архиве).
2. Распакуйте полученный архив `db_course_project_starter.zip` в рабочую папку на компьютере и откройте терминал внутри распакованной папки:
   ```bash
   git init
   git branch -M main
   git add .
   git commit -m "chore: инициализация структуры группового проекта"
   git remote add origin https://github.com/<ваш-логин>/<имя-репозитория>.git
   git push -u origin main
   ```
3. Создайте общую ветку разработки `dev` и отправьте её на сервер:
   ```bash
   git checkout -b dev
   git push -u origin dev
   ```
4. Пригласите двух сокомандников в репозиторий:
   - GitHub: **Settings → Collaborators → Add people** (указать их GitHub-ники/email).

---

## 2. Как работает каждый участник (чтобы не было конфликтов)

### Схема веток
- `main` — **только чистовая, проверенная версия** (сливаем из `dev` после интеграционного теста в День 12 и финально в День 14).
- `dev` — **основная рабочая ветка команды**, куда сливаются готовые задачи через Pull Request.
- Личные ветки по задачам:
  - Аналитик: `feat/analyst-schema`, `feat/analyst-access-matrix`, `feat/analyst-queries`
  - Администратор: `feat/admin-triggers`, `feat/admin-roles`, `feat/admin-stats`
  - Разработчик: `feat/dev-python-access`, `feat/dev-explain-optimize`

### Ежедневный цикл работы
```bash
# 1. Перед началом новой задачи обновите локальный dev
git checkout dev
git pull origin dev

# 2. Создайте ветку под свою задачу
git checkout -b feat/analyst-schema

# 3. Работайте над файлами, проверяйте статус
git status

# 4. Добавьте изменения и сделайте понятный коммит
git add sql/schema.sql docs/analysis/data_map.md
git commit -m "feat(schema): добавлены 8 таблиц, ограничения и базовый индекс"

# 5. Отправьте ветку на GitHub
git push -u origin feat/analyst-schema
```

### Слияние через Pull Request (PR)
1. На GitHub появится кнопка **Compare & pull request** — нажмите её.
2. **ВАЖНО:** выберите `base: dev` ← `compare: feat/...` (НЕ в `main`!).
3. Кратко напишите, что сделано, и назначьте одного сокомандника в **Reviewers** (это ещё и помогает готовиться к перекрёстной защите!).
4. После одобрения нажмите **Merge pull request**.

---

## 3. Правила оформления коммитов (Conventional Commits)

Используйте короткие префиксы — это делает историю чистой и добавляет плюсов на защите (критерий «Воспроизводимость и документация» — 15% оценки):
- `feat:` — новая функциональность (`feat(queries): добавлены CTE и materialized view`)
- `fix:` — исправление ошибки (`fix(triggers): исправлена проверка деления на ноль`)
- `docs:` — документация и диаграммы (`docs(analysis): добавлена ER-диаграмма и карта данных`)
- `perf:` — оптимизация и индексы (`perf(sql): добавлен составной индекс для запроса ТОП-5`)
- `chore:` — настройки, `.gitignore`, зависимости (`chore: добавлен requirements.txt`)

---

## 4. Что НИКОГДА нельзя отправлять в репозиторий

1. **Файл `.env`, пароли, токены доступа к GitHub.**
2. **Сырые CSV/Parquet на миллион строк** (GitHub заблокирует push файла > 100 MB, а репозиторий станет неподъёмным). Вместо этого в `README.md` даётся ссылка на датасет, а в `python/db_access.py` — скрипт загрузки.
3. **Папки `.venv/`, `__pycache__/`, `.idea/`, `.vscode/`** — они уже исключены в `.gitignore`.

---

## 5. Как открыть доступ преподавателю перед защитой (День 16)

- **GitHub:** Settings → Collaborators → Add people → ввести GitHub-логин или email преподавателя (роль Read/Write по его требованию).
- Убедитесь, что в ветке `main` лежат все финальные файлы, включая `report.pdf`, `er_diagram.png`, `data_flow.png` и заполненную таблицу `EXPLAIN ANALYZE` в `README.md`.
