# Матрица доступа и защита данных

Права рассчитаны на учебную БД PostgreSQL с данными Home Credit. Матрица описывает, что нужно настроить в `sql/roles.sql`. Имена таблиц и столбцов сверены со схемой из [PR #19](https://github.com/zuzegor2211-maker/database/pull/19).

## 1. Роли

- `credit_analyst` смотрит сводку по группам заёмщиков через `v_borrowers_anonymized`. Выгружает только результат этого представления.
- `credit_operator` ведёт карточки заёмщиков, заявки и платежи. Смотрит договоры и график взносов, чтобы привязать платёж. Решение по статусу договора принимает комитет.
- `loan_committee` смотрит договоры, залоги и отчётность, запускает запросы 1-3 и меняет только `loans.status`.
- `db_admin` управляет объектами проекта, правами, резервным копированием и восстановлением. Читает журнал аудита и проверяет его наполнение.

Пользователи входят под отдельными логинами. Им выдаётся рабочая роль по задаче. Служебная роль `audit_writer` используется триггером без возможности входа.

## 2. Матрица доступа

Операции, не указанные в разрешениях, закрыты. Для строк с группами таблиц права одинаковы для всех перечисленных таблиц.

| Сущность | Категория данных | Роль | Разрешённые операции | Запрещённые операции | Основание ограничения (закон / бизнес-правило) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `borrowers` | ФИО, ИНН и идентификатор заёмщика | `credit_operator` | `SELECT`, `INSERT (full_name, tax_id)`, `UPDATE (full_name, tax_id)` | Остальные изменения, удаление, выдача прав | 152-ФЗ, ст. 5 и 19: доступ для работы с карточкой |
| `loan_applications` | Данные о доходе и возрасте, сведения по заявке | `credit_operator` | `SELECT`, `INSERT` без `target`, `UPDATE` редактируемых полей заявки | Запись в `target`, обновление ключей и `source_split`, удаление | 152-ФЗ, ст. 5 и 19: минимизация и целостность исходной разметки |
| `payments` | Сведения о платежах | `credit_operator` | `SELECT`, `INSERT`, `UPDATE` только `paid_day_offset`, `paid_amount` | Изменение привязки и номера строки источника, удаление | Бизнес-правило: сохраняем связь с взносом и историю импорта |
| `loans`, `loan_installments`, `loan_types` | Договоры, графики и справочник | `credit_operator` | `SELECT` | Изменение договоров, графиков и справочника | Бизнес-правило: оператор проверяет договор перед внесением платежа |
| `loans` | Суммы, ставки, статусы и связанные ID | `loan_committee` | `SELECT`, `UPDATE (status)` | Запись в другие поля, добавление и удаление договора | Бизнес-правило: решение комитета фиксируется отдельно |
| `collaterals`, `financial_reports`, `loan_types` | Оценки залога, выручка, прибыль и справочник | `loan_committee` | `SELECT` | Изменение и выгрузка необработанных записей в общий доступ | В проекте это служебные сведения. Комитет использует их для решения по кредиту |
| `borrowers`, `loan_applications`, `guarantors`, `loan_guarantors` | Прямые и связанные ПДн | `credit_analyst`, `loan_committee` | Доступа к таблицам нет | Прямое чтение и изменение | 152-ФЗ, ст. 5 и 19: рабочих сводок и сведений о договоре достаточно |
| `previous_applications`, `loan_origins`, `bureau_loans`, `bureau_monthly_statuses`, `pos_cash_monthly_balances`, `card_monthly_balances` | Связанная история и финансовые сведения | `credit_operator`, `loan_committee`, `credit_analyst` | Доступа к таблицам нет | Прямое чтение и изменение | 152-ФЗ, ст. 5 и 19: исходная история доступна при загрузке и сопровождении |
| `loans`, `collaterals`, `financial_reports`, `payments`, `loan_installments`, `loan_types` | Финансовые сведения и рабочий справочник | `credit_analyst` | `SELECT` агрегатов из разрешённого `VIEW` | Доступ к строкам базовых таблиц | Бизнес-правило: только сводная аналитика |
| `v_borrowers_anonymized` | Группы заёмщиков без индивидуальных записей | `credit_analyst`, `loan_committee` | `SELECT` | `INSERT`, `UPDATE`, `DELETE`, выдача прав | 152-ФЗ, ст. 5 и 19: минимум нужных данных |
| `mv_borrower_risk_mart` | Сведения на уровне заёмщика | `credit_analyst`, `credit_operator`, `loan_committee` | Доступа к текущему проекту витрины нет | Прямое чтение и экспорт | В проекте витрины из #20 есть `borrower_id` и точный доход. Для выдачи прав нужна отдельная проверка состава полей |
| `audit_log` | Закрытый журнал, включая снимки записей | `db_admin` | `SELECT` | Ручные `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE` при штатной работе | 152-ФЗ, ст. 19 и правило целостности журнала |
| `audit_log` | Закрытый журнал | `credit_analyst`, `credit_operator`, `loan_committee` | Доступа нет | Любой доступ к журналу | В снимках могут быть ПДн и финансовые сведения |
| `audit_log` | Закрытый журнал | `audit_writer` | `INSERT` через триггер | Чтение и изменение существующих записей | Бизнес-правило: журнал только дополняется |
| Остальные объекты проекта | Данные нужного уровня доступа | `db_admin` | Обслуживание, управление объектами и правами, загрузка, проверка и восстановление | Публикация исходных данных и резервных копий | 152-ФЗ, ст. 19 и регламент учебной БД |

Основания для режима доступа приведены для проекта. Для реальной БД коммерческая тайна зависит от режима, введённого владельцем сведений. Режим и меры защиты уточняются отдельно. [152-ФЗ](https://mintrud.gov.ru/docs/laws/130) · [98-ФЗ](https://rospatent.gov.ru/ru/documents/fed-zakon-98-29072004/download#page=1) · [149-ФЗ, статья 9](https://rosstat.gov.ru/storage/mediabank/%D0%A4%D0%B5%D0%B4%D0%B5%D1%80%D0%B0%D0%BB%D1%8C%D0%BD%D1%8B%D0%B9%20%D0%B7%D0%B0%D0%BA%D0%BE%D0%BD%20%D0%BE%D1%82%2027.07.2006%20%E2%84%96149-%D0%A4%D0%97.html)

## 3. Защита данных

### Обезличивание для аналитика

`v_borrowers_anonymized` показывает диапазон числа договоров (`0`, `1`, `2-3`, `4+`), число заёмщиков в группе и долю заёмщиков с активным или дефолтным договором. Группы меньше 10 заёмщиков скрыты. Доля доступна, когда в каждой из двух подгрупп (с таким договором и без него) есть хотя бы 10 человек. Порог 10 выбран для учебного проекта. Перед внешней выгрузкой проверяем состав отчёта и риск сопоставления с другими выгрузками.

- ФИО, ИНН, `borrower_id`, `guarantor_id`, точный доход, возраст, исходные номера заявок и `target` из представления исключены. Хеши идентификаторов тоже не выводятся.
- Паспортов, адресов, телефонов и контактов поручителей в текущей схеме нет. При добавлении этих полей доступ аналитика по-прежнему идёт только через представление.
- Права на исходные таблицы у `credit_analyst` отсутствуют. У представления задан `security_barrier`, доступ к таблицам проверяется от имени владельца представления. [Документация PostgreSQL по VIEW](https://www.postgresql.org/docs/16/sql-createview.html)

### Журнал аудита

- Настроить `AFTER INSERT OR UPDATE OR DELETE FOR EACH ROW` на `borrowers`, `loan_applications`, `previous_applications`, `loans`, `loan_origins`, `guarantors`, `loan_guarantors`, `collaterals`, `financial_reports`, `loan_installments`, `payments`, `bureau_loans`, `bureau_monthly_statuses`, `pos_cash_monthly_balances`, `card_monthly_balances`.
- `audit_log` хранит логин, время, таблицу и операцию. Для `INSERT` записывается `new_data`, для `DELETE` записывается `old_data`, для `UPDATE` записываются оба значения. Исключить из JSON ФИО, ИНН и будущие паспортные и контактные поля. Журнал и его копии хранятся закрыто.
- Триггер пишет в той же транзакции. Для `SECURITY DEFINER` фиксируем `SESSION_USER` как логин подключения, используем полное имя `public.audit_log` и `SET search_path = pg_catalog, pg_temp`. Владелец функции `audit_writer` получает только права на вставку в журнал и его последовательность. Владелец журнала и учётка развёртывания хранятся отдельно от штатной роли `db_admin`.

### Шифрование

- Для сетевых подключений включить TLS. На сервере использовать `hostssl`, для `psycopg` и `psql` включить `sslmode=verify-full` и доверенный сертификат CA. Сертификаты и пароли не хранить в Git. [TLS в PostgreSQL](https://www.postgresql.org/docs/16/libpq-ssl.html)
- Шифровать диск или том PostgreSQL, архив WAL, дампы и временное хранилище экспорта. Ключи держать отдельно от копий и выдавать только ответственным за восстановление.
- Если в схеме появятся настоящие паспортные и контактные данные, предусмотреть шифрование этих полей на уровне приложения. Ключи хранятся отдельно, расшифровка выдаётся только для рабочих операций с этими полями. В учебной базе используются открытые обезличенные данные и синтетические записи.

### Резервные копии и сроки хранения

| Что | Регламент учебного проекта | Хранение |
| :--- | :--- | :--- |
| Логическая копия | Ежедневно в 02:00 по Москве `pg_dump -Fc`, копия шифруется и переносится в отдельное хранилище | 14 дней |
| Восстановление на момент времени | `pg_basebackup` раз в неделю и непрерывная архивация WAL. Хранить базовую копию и всю цепочку WAL, необходимую для окна восстановления | Окно 14 дней |
| Аудит | Журнал доступен администраторам, факт проверки и восстановления фиксируется отдельно | 90 дней или до удаления учебной среды, если оно наступит раньше |
| Учебные договоры, отчётность и экспорт | После завершения учебной работы закрыть доступ и удалить лишние выгрузки. Данные и резервные копии удаляются по регламенту ответственного за среду | До конца курса и не более 30 дней после защиты для учебных данных |

Раз в месяц и перед защитой восстановить копию в отдельную БД через `pg_restore`, проверить строки, связи и наличие записей аудита. WAL восстанавливается от физической базовой копии. Сроки выше выбраны для учебного проекта. [Архивация WAL и PITR](https://www.postgresql.org/docs/16/continuous-archiving.html)

## 4. Проект прав PostgreSQL

Команды применяет владелец учебной БД после создания схемы и `v_borrowers_anonymized`. Роли создаются один раз. После `REVOKE` настраиваем права снизу вверх. Если ранее выдавались права на отдельные колонки, убрать их отдельным `REVOKE` и проверить итоговые права, включая членство в группах. Рабочим пользователям не выдаём владение таблицами, права суперпользователя и `WITH GRANT OPTION`.

Владелец БД передаёт `db_admin` владение обычными таблицами, связанными последовательностями и представлениями проекта. `public` и `audit_log` остаются у роли развёртывания. Служебным логинам дают членство только в тех группах, которыми они должны пользоваться. Выдачу групп выполняет владелец ролей. Витрину из #20 можно публиковать для аналитика после проверки и выпуска отдельного агрегированного представления.

```sql
CREATE ROLE credit_analyst NOLOGIN;
CREATE ROLE credit_operator NOLOGIN;
CREATE ROLE loan_committee NOLOGIN;
CREATE ROLE db_admin NOLOGIN;
CREATE ROLE audit_writer NOLOGIN;

REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO credit_analyst, credit_operator, loan_committee, audit_writer;
GRANT USAGE, CREATE ON SCHEMA public TO db_admin;

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, credit_analyst, credit_operator, loan_committee;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC, credit_analyst, credit_operator, loan_committee;

GRANT SELECT ON public.v_borrowers_anonymized TO credit_analyst, loan_committee;

GRANT SELECT ON public.loans, public.loan_installments, public.loan_types TO credit_operator;
GRANT SELECT ON public.borrowers, public.loan_applications TO credit_operator;
GRANT SELECT, INSERT ON public.payments TO credit_operator;
GRANT INSERT (full_name, tax_id) ON public.borrowers TO credit_operator;
GRANT INSERT (application_id, borrower_id, loan_type_id, birth_day_offset, income_type,
              declared_income, credit_amount, annuity_amount, source_split)
    ON public.loan_applications TO credit_operator;
GRANT UPDATE (full_name, tax_id) ON public.borrowers TO credit_operator;
GRANT UPDATE (loan_type_id, birth_day_offset, income_type, declared_income, credit_amount, annuity_amount)
    ON public.loan_applications TO credit_operator;
GRANT UPDATE (paid_day_offset, paid_amount) ON public.payments TO credit_operator;
GRANT USAGE ON SEQUENCE public.borrowers_borrower_id_seq, public.payments_payment_id_seq TO credit_operator;

GRANT SELECT ON public.loans, public.collaterals, public.financial_reports, public.loan_types TO loan_committee;
GRANT UPDATE (status) ON public.loans TO loan_committee;

REVOKE ALL ON public.audit_log FROM PUBLIC, db_admin, audit_writer;
GRANT SELECT ON public.audit_log TO db_admin;
GRANT INSERT (changed_by, table_name, operation, old_data, new_data) ON public.audit_log TO audit_writer;
GRANT USAGE ON SEQUENCE public.audit_log_audit_id_seq TO audit_writer;

ALTER DEFAULT PRIVILEGES FOR ROLE db_admin REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
```

После создания функций администратор отзывает у `PUBLIC` права `EXECUTE` на `public.fn_calculate_credit_risk(BIGINT)`, `public.fn_check_loan_limit()` и `public.fn_audit_trigger()`. Выдавать `EXECUTE` на функцию аудита только роли, которая создаёт триггер. Владелец представления должен иметь `SELECT` на `borrowers` и `loans`. Для `audit_writer` не выдаём членство пользователям и право менять существующие строки аудита. Права на рабочие объекты и системное администрирование проверяются отдельно. [GRANT в PostgreSQL](https://www.postgresql.org/docs/16/sql-grant.html)

При проверке `SET ROLE credit_analyst` чтение `v_borrowers_anonymized` должно работать, чтение `borrowers` и `audit_log` должно вернуть отказ. Для оператора проверяем обновление `payments.paid_amount` и отказ при удалении. Для комитета проверяем `UPDATE loans.status` и отказ при изменении `principal_amount`. Проверки изменений выполняем на учебных данных внутри транзакции с `ROLLBACK`.
