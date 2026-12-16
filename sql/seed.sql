-- =============================================================================
-- Файл: sql/seed.sql
-- Описание: Компактный воспроизводимый набор тестовых данных (по 6-12 строк на
--           таблицу) для быстрого демо-запуска и проверки запросов, ролей,
--           функции риска и триггеров без загрузки полного датасета.
-- =============================================================================

BEGIN;

-- 1. Заёмщики (учебные ПДн для проверки 152-ФЗ и обезличенного VIEW)
INSERT INTO borrowers (borrower_id, full_name, tax_id) VALUES
    (100001, 'Иванов Алексей Сергеевич',    '770100100001'),
    (100002, 'Петрова Мария Дмитриевна',    '770100100002'),
    (100003, 'Сидоров Дмитрий Андреевич',   '770100100003'),
    (100004, 'Кузнецова Елена Викторовна',  '770100100004'),
    (100005, 'Смирнов Николай Павлович',    '770100100005'),
    (100006, 'Волкова Ольга Игоревна',      '770100100006'),
    (100007, 'Морозов Артём Олегович',      '770100100007'),
    (100008, 'Новикова Татьяна Сергеевна',  '770100100008')
ON CONFLICT (borrower_id) DO NOTHING;

-- 2. Справочник типов кредитных продуктов
INSERT INTO loan_types (loan_type_id, source_system, type_name) VALUES
    (1, 'home_credit', 'Cash loans'),
    (2, 'home_credit', 'Revolving loans'),
    (3, 'home_credit', 'Consumer loans'),
    (4, 'bureau',      'Consumer credit'),
    (5, 'bureau',      'Credit card'),
    (6, 'bureau',      'Mortgage'),
    (7, 'bureau',      'Car loan')
ON CONFLICT (loan_type_id) DO NOTHING;

-- 3. Поручители (учебные данные, ПДн)
INSERT INTO guarantors (guarantor_id, full_name, tax_id, data_origin) VALUES
    (1, 'Соколов Игорь Валерьевич',   '770200200001', 'synthetic'),
    (2, 'Лебедева Анна Николаевна',   '770200200002', 'synthetic'),
    (3, 'Козлов Максим Евгеньевич',   '770200200003', 'synthetic'),
    (4, 'Фёдорова Светлана Юрьевна',  '770200200004', 'synthetic'),
    (5, 'Егоров Павел Александрович', '770200200005', 'synthetic')
ON CONFLICT (guarantor_id) DO NOTHING;

-- 4. Финансовая отчётность заёмщиков (2024 и 2025 гг. для ТОП-5 и триггера 50%)
INSERT INTO financial_reports (report_id, borrower_id, report_year, revenue, net_profit, data_origin) VALUES
    (1,  100001, 2025, 4800000.00, 1450000.00, 'synthetic'),
    (2,  100002, 2025, 3600000.00,  980000.00, 'synthetic'),
    (3,  100003, 2025, 6200000.00, 2100000.00, 'synthetic'),
    (4,  100004, 2025, 2900000.00,  720000.00, 'synthetic'),
    (5,  100005, 2025, 5100000.00, 1680000.00, 'synthetic'),
    (6,  100006, 2025, 4200000.00, 1210000.00, 'synthetic'),
    (7,  100007, 2025, 1800000.00,  310000.00, 'synthetic'),
    (8,  100008, 2025, 2400000.00,  540000.00, 'synthetic'),
    (9,  100001, 2024, 4100000.00, 1180000.00, 'synthetic'),
    (10, 100003, 2024, 5500000.00, 1820000.00, 'synthetic')
ON CONFLICT (report_id) DO NOTHING;

-- 5. Текущие заявки (SK_ID_CURR)
INSERT INTO loan_applications (
    application_id, borrower_id, loan_type_id, birth_day_offset,
    income_type, declared_income, credit_amount, annuity_amount, source_split, target
) VALUES
    (100001, 100001, 1, -13500, 'Working',              225000.000,  850000.000, 32500.000, 'train', FALSE),
    (100002, 100002, 1, -11200, 'Commercial associate', 180000.000,  640000.000, 24700.000, 'train', FALSE),
    (100003, 100003, 1, -15800, 'Commercial associate', 310000.000, 1200000.000, 46200.000, 'train', FALSE),
    (100004, 100004, 2, -10400, 'State servant',        145000.000,  450000.000, 18500.000, 'train', TRUE),
    (100005, 100005, 1, -14200, 'Working',              260000.000,  950000.000, 35800.000, 'train', FALSE),
    (100006, 100006, 1, -12900, 'Working',              210000.000,  780000.000, 29400.000, 'train', FALSE),
    (100007, 100007, 2,  -9800, 'Working',               95000.000,  520000.000, 21100.000, 'train', TRUE),
    (100008, 100008, 1, -16100, 'Pensioner',            120000.000,  360000.000, 15400.000, 'test',  NULL)
ON CONFLICT (application_id) DO NOTHING;

-- 6. Предыдущие заявки (SK_ID_PREV)
INSERT INTO previous_applications (
    previous_application_id, application_id, loan_type_id,
    requested_amount, credit_amount, application_status, decision_day_offset
) VALUES
    (2000001, 100001, 1,  800000.000,  800000.000, 'Approved',  -420),
    (2000002, 100002, 3,  500000.000,  500000.000, 'Approved',  -310),
    (2000003, 100003, 1, 1100000.000, 1100000.000, 'Approved',  -500),
    (2000004, 100004, 2,  400000.000,  400000.000, 'Approved',  -260),
    (2000005, 100005, 1,  900000.000,  900000.000, 'Approved',  -380),
    (2000006, 100006, 3,  650000.000,  650000.000, 'Approved',  -290),
    (2000007, 100007, 2,  500000.000,  500000.000, 'Approved',  -190),
    (2000008, 100008, 1,  300000.000,  NULL,       'Refused',   -150)
ON CONFLICT (previous_application_id) DO NOTHING;

-- 7. Кредитные договоры (часть ACTIVE, часть CLOSED; разные уровни риска)
INSERT INTO loans (
    loan_id, borrower_id, loan_type_id, principal_amount, interest_rate,
    issue_date, status, outstanding_principal, data_origin
) VALUES
    (1, 100001, 1,  800000.000, 14.50, '2025-02-15', 'ACTIVE', 520000.00, 'dataset'),
    (2, 100002, 3,  500000.000, 16.00, '2025-04-10', 'ACTIVE', 340000.00, 'dataset'),
    (3, 100003, 1, 1100000.000, 12.90, '2024-11-20', 'ACTIVE', 780000.00, 'dataset'),
    (4, 100004, 2,  400000.000, 21.50, '2025-05-05', 'ACTIVE', 385000.00, 'dataset'),
    (5, 100005, 1,  900000.000, 13.80, '2025-01-12', 'ACTIVE', 610000.00, 'dataset'),
    (6, 100006, 3,  650000.000, 15.20, '2024-09-01', 'CLOSED',      0.00, 'dataset'),
    (7, 100007, 2,  500000.000, 22.90, '2025-06-18', 'ACTIVE', 490000.00, 'dataset')
ON CONFLICT (loan_id) DO NOTHING;

-- 8. Связь кредитных договоров с предыдущими заявками (1:0..1)
INSERT INTO loan_origins (loan_id, previous_application_id) VALUES
    (1, 2000001),
    (2, 2000002),
    (3, 2000003),
    (4, 2000004),
    (5, 2000005),
    (6, 2000006),
    (7, 2000007)
ON CONFLICT (loan_id) DO NOTHING;

-- 9. Залоги (у договоров 2, 4 и 7 обеспечение < 80% от суммы кредита для Запроса 2!)
INSERT INTO collaterals (collateral_id, loan_id, collateral_type, appraised_value, appraisal_date, data_origin) VALUES
    (1, 1, 'Недвижимость', 950000.00, '2025-02-10', 'synthetic'),  -- 118.8% (>= 80%)
    (2, 2, 'Автомобиль',   350000.00, '2025-04-05', 'synthetic'),  -- 70.0%  (< 80%)
    (3, 3, 'Недвижимость', 1350000.00,'2024-11-15', 'synthetic'),  -- 122.7% (>= 80%)
    (4, 4, 'Депозит',      240000.00, '2025-05-01', 'synthetic'),  -- 60.0%  (< 80%)
    (5, 5, 'Автомобиль',   820000.00, '2025-01-08', 'synthetic'),  -- 91.1%  (>= 80%)
    (6, 6, 'Оборудование', 600000.00, '2024-08-25', 'synthetic'),  -- 92.3%  (>= 80%)
    (7, 7, 'Автомобиль',   310000.00, '2025-06-12', 'synthetic')   -- 62.0%  (< 80%)
ON CONFLICT (collateral_id) DO NOTHING;

-- 10. Связь договоров и поручителей (M:N)
INSERT INTO loan_guarantors (loan_id, guarantor_id, guarantee_amount) VALUES
    (1, 1, 400000.00),
    (2, 2, 250000.00),
    (3, 1, 500000.00),
    (3, 3, 600000.00),
    (4, 4, 200000.00),
    (7, 5, 300000.00)
ON CONFLICT (loan_id, guarantor_id) DO NOTHING;

-- 11. График плановых взносов
INSERT INTO loan_installments (
    installment_id, loan_id, installment_version, installment_number, due_day_offset, scheduled_amount
) VALUES
    (1, 1, 1, 1, -390, 32500.000),
    (2, 1, 1, 2, -360, 32500.000),
    (3, 2, 1, 1, -280, 24700.000),
    (4, 3, 1, 1, -470, 46200.000),
    (5, 4, 1, 1, -230, 18500.000),
    (6, 5, 1, 1, -350, 35800.000),
    (7, 7, 1, 1, -160, 21100.000)
ON CONFLICT (installment_id) DO NOTHING;

-- 12. Фактические платежи по взносам
INSERT INTO payments (
    payment_id, installment_id, paid_day_offset, paid_amount, source_part, source_row_number
) VALUES
    (1, 1, -392, 32500.000, 0, 1),
    (2, 2, -361, 32500.000, 0, 2),
    (3, 3, -278, 24700.000, 0, 3),
    (4, 4, -471, 46200.000, 0, 4),
    (5, 5, -215, 18500.000, 0, 5),
    (6, 6, -351, 35800.000, 0, 6),
    (7, 7, -145, 15000.000, 0, 7)
ON CONFLICT (payment_id) DO NOTHING;

-- 13. Помесячные балансы POS / наличных кредитов
INSERT INTO pos_cash_monthly_balances (
    loan_id, month_offset, contract_status, remaining_installments, days_past_due
) VALUES
    (1, -2, 'Active',    18, 0),
    (1, -1, 'Active',    17, 0),
    (2, -1, 'Active',    14, 2),
    (6, -1, 'Completed',  0, 0)
ON CONFLICT (loan_id, month_offset) DO NOTHING;

-- 14. Помесячные балансы по кредитным картам
INSERT INTO card_monthly_balances (
    loan_id, month_offset, balance_amount, credit_limit, days_past_due
) VALUES
    (4, -2, 370000.000, 400000.000,  0),
    (4, -1, 385000.000, 400000.000, 15),
    (7, -1, 490000.000, 500000.000, 18)
ON CONFLICT (loan_id, month_offset) DO NOTHING;

-- 15. Кредиты из кредитного бюро
INSERT INTO bureau_loans (
    bureau_loan_id, application_id, loan_type_id, credit_status, currency_code,
    credit_day_offset, credit_amount, outstanding_amount, overdue_amount
) VALUES
    (5000001, 100001, 4, 'Active', 'currency 1', -520,  350000.000, 120000.000,     0.000),
    (5000002, 100002, 5, 'Active', 'currency 1', -410,  150000.000,  85000.000,     0.000),
    (5000003, 100003, 6, 'Closed', 'currency 1', -980, 2500000.000,      0.000,     0.000),
    (5000004, 100004, 4, 'Active', 'currency 1', -300,  220000.000, 195000.000, 12500.000),
    (5000005, 100007, 7, 'Active', 'currency 1', -210,  600000.000, 540000.000, 28000.000)
ON CONFLICT (bureau_loan_id) DO NOTHING;

-- 16. Помесячные статусы кредитов из бюро
INSERT INTO bureau_monthly_statuses (bureau_loan_id, month_offset, status_code) VALUES
    (5000001, -2, '0'),
    (5000001, -1, '0'),
    (5000002, -1, '0'),
    (5000003, -1, 'C'),
    (5000004, -1, '1'),
    (5000005, -1, '2')
ON CONFLICT (bureau_loan_id, month_offset) DO NOTHING;

-- Синхронизация последовательностей после явной вставки ID
SELECT setval(pg_get_serial_sequence('borrowers', 'borrower_id'),             COALESCE((SELECT MAX(borrower_id) FROM borrowers), 1));
SELECT setval(pg_get_serial_sequence('loan_types', 'loan_type_id'),           COALESCE((SELECT MAX(loan_type_id) FROM loan_types), 1));
SELECT setval(pg_get_serial_sequence('guarantors', 'guarantor_id'),           COALESCE((SELECT MAX(guarantor_id) FROM guarantors), 1));
SELECT setval(pg_get_serial_sequence('financial_reports', 'report_id'),       COALESCE((SELECT MAX(report_id) FROM financial_reports), 1));
SELECT setval(pg_get_serial_sequence('loans', 'loan_id'),                     COALESCE((SELECT MAX(loan_id) FROM loans), 1));
SELECT setval(pg_get_serial_sequence('collaterals', 'collateral_id'),         COALESCE((SELECT MAX(collateral_id) FROM collaterals), 1));
SELECT setval(pg_get_serial_sequence('loan_installments', 'installment_id'),  COALESCE((SELECT MAX(installment_id) FROM loan_installments), 1));
SELECT setval(pg_get_serial_sequence('payments', 'payment_id'),               COALESCE((SELECT MAX(payment_id) FROM payments), 1));

COMMIT;