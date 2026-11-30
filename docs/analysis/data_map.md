# Анализ предметной области и карта данных (Этап 1)

> **Ответственный:** Аналитик.

## 1. Источник датасета

- **Датасет** — Home Credit Default Risk, данные для оценки кредитного риска.
- **Источники** — [Home Credit Default Risk на Kaggle](https://www.kaggle.com/competitions/home-credit-default-risk/data) · [Parquet-снимок на Hugging Face](https://huggingface.co/datasets/mohameddhameem/home-credit-default-risk/tree/0c3a5ef31b39190ca2ac649d79b42c7f5b078227).
- **Версия и формат** — `0c3a5ef31b39190ca2ac649d79b42c7f5b078227`, 13 файлов Parquet, 1 197 705 099 байт.
- **Объём** — **58 489 893 строк** в восьми таблицах данных. `sample_submission` — шаблон выгрузки для соревнования, поэтому он исключён из объёма и профиля.
- **Словарь полей** — [HomeCredit_columns_description.csv](https://huggingface.co/datasets/Rohanerk/home-credit-default-risk/blob/main/HomeCredit_columns_description.csv).

### 1.1. Состав и объём таблиц

| Таблица | Строки | Столбцы | Столбцы с пропусками | Пропуски, ячеек | Что означает строка | Поля для связей и детализации |
| :--- | ---: | ---: | ---: | ---: | :--- | :--- |
| `application_train_dated` | 307 511 | 123 | 67 | 9 152 465 | Текущая заявка из обучающей части. | `SK_ID_CURR` |
| `application_test` | 48 744 | 121 | 64 | 1 404 419 | Текущая заявка из тестовой части. | `SK_ID_CURR` |
| `bureau` | 1 716 428 | 17 | 7 | 3 939 947 | Кредит в другой организации по сведениям кредитного бюро. | `SK_ID_BUREAU`, `SK_ID_CURR` |
| `bureau_balance` | 27 299 925 | 3 | 0 | 0 | Месячный статус кредита из бюро. | `SK_ID_BUREAU`, `MONTHS_BALANCE` |
| `previous_application` | 1 670 214 | 37 | 16 | 11 109 336 | Предыдущая заявка в Home Credit, включая отклонённые. | `SK_ID_PREV`, `SK_ID_CURR` |
| `POS_CASH_balance` | 10 001 358 | 8 | 2 | 52 158 | Месячный снимок предыдущего POS- или наличного кредита. | `SK_ID_PREV`, `SK_ID_CURR`, `MONTHS_BALANCE` |
| `credit_card_balance` | 3 840 312 | 23 | 9 | 5 877 356 | Месячный снимок предыдущего кредита по карте. | `SK_ID_PREV`, `SK_ID_CURR`, `MONTHS_BALANCE` |
| `installments_payments` | 13 605 401 | 8 | 2 | 5 810 | Запись о платеже по взносу и его плановых параметрах. | `SK_ID_PREV`, `SK_ID_CURR`, `NUM_INSTALMENT_NUMBER` |

`SK_ID_CURR` связывает записи с текущей заявкой, `SK_ID_PREV` — с предыдущей заявкой Home Credit, `SK_ID_BUREAU` — с кредитом из бюро. Поля приведены для сопоставления записей. Ограничения уникальности и полноту связей нужно подтвердить при построении схемы БД.

### 1.2. Типы столбцов и пропуски

Проверены все строки. PyArrow читал Parquet пакетами по 100 000 строк, а pandas считал `len(frame)`, `frame.dtypes` и `frame.isna().sum()`. Доля пропусков рассчитана от числа строк соответствующей таблицы. Строковые маркеры вроде `XNA` сохранялись как исходные значения. Типы pandas приведены по всем пакетам, поэтому для отдельных полей возможны несколько типов.

### 1.3. Поля для проектирования

Для первого этапа отобраны 29 полей для оценки риска, расчёта задолженности и связи записей. Из отбора исключены поля с долей пропусков выше 80 %. `application_test` сохраняет доступные поля текущих заявок и содержит записи без `TARGET`.

| Таблица | Поля для первой версии схемы | Максимальная доля пропусков среди выбранных полей |
| :--- | :--- | :--- |
| `application_train_dated` | `SK_ID_CURR`, `NAME_CONTRACT_TYPE`, `AMT_INCOME_TOTAL`, `AMT_CREDIT`, `TARGET`, `DAYS_BIRTH`, `NAME_INCOME_TYPE` | 0 % |
| `previous_application` | `SK_ID_PREV`, `NAME_CONTRACT_STATUS`, `AMT_APPLICATION`, `DAYS_DECISION` | 0 % |
| `bureau` | `SK_ID_BUREAU`, `CREDIT_ACTIVE`, `CREDIT_TYPE`, `DAYS_CREDIT`, `AMT_CREDIT_SUM`, `AMT_CREDIT_SUM_DEBT`, `AMT_CREDIT_SUM_OVERDUE` | `AMT_CREDIT_SUM_DEBT` — 15,0119 % |
| `bureau_balance` | `MONTHS_BALANCE`, `STATUS` | 0 % |
| `POS_CASH_balance` | `SK_DPD`, `CNT_INSTALMENT_FUTURE` | `CNT_INSTALMENT_FUTURE` — 0,2608 % |
| `credit_card_balance` | `AMT_BALANCE`, `AMT_CREDIT_LIMIT_ACTUAL` | 0 % |
| `installments_payments` | `NUM_INSTALMENT_NUMBER`, `DAYS_INSTALMENT`, `DAYS_ENTRY_PAYMENT`, `AMT_INSTALMENT`, `AMT_PAYMENT` | `DAYS_ENTRY_PAYMENT` — 0,0214 % |

- **Данные заявителя.** `DAYS_BIRTH`, `NAME_INCOME_TYPE`, `AMT_INCOME_TOTAL` и связанные записи с `SK_ID_CURR` могут относиться к персональным данным, если по ним можно определить физическое лицо. В учебной схеме их следует считать данными ограниченного доступа. [Статья 3 152-ФЗ](https://mintrud.gov.ru/docs/laws/130)
- **Кредитные и финансовые сведения.** `AMT_APPLICATION`, `AMT_CREDIT`, `AMT_CREDIT_SUM_DEBT`, `AMT_CREDIT_LIMIT_ACTUAL`, `AMT_PAYMENT` и `TARGET` в модели следует отнести к ограниченному доступу. В реальной организации коммерческая тайна предполагает введённый обладателем режим, поэтому это проектная классификация полей, а не правовой статус открытой выгрузки. [Статья 3 98-ФЗ](https://rospatent.gov.ru/ru/documents/fed-zakon-98-29072004/download#page=1)
- **Справочные значения.** Списки типов кредита и статусов можно хранить отдельно от записей о конкретных заявках, договорах и платежах.

### 1.4. Полный профиль столбцов

<details>
<summary><code>application_train_dated</code> · 123 столбцов</summary>

| Поле | Тип Arrow из Parquet | Тип в pandas | Пропуски | Доля строк |
| :--- | :--- | :--- | ---: | ---: |
| `SK_ID_CURR` | `int64` | `int64` | 0 | 0,0000 % |
| `application_date` | `string` | `str` | 0 | 0,0000 % |
| `TARGET` | `int64` | `int64` | 0 | 0,0000 % |
| `NAME_CONTRACT_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `CODE_GENDER` | `string` | `str` | 0 | 0,0000 % |
| `FLAG_OWN_CAR` | `string` | `str` | 0 | 0,0000 % |
| `FLAG_OWN_REALTY` | `string` | `str` | 0 | 0,0000 % |
| `CNT_CHILDREN` | `int64` | `int64` | 0 | 0,0000 % |
| `AMT_INCOME_TOTAL` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_CREDIT` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_ANNUITY` | `double` | `float64` | 12 | 0,0039 % |
| `AMT_GOODS_PRICE` | `double` | `float64` | 278 | 0,0904 % |
| `NAME_TYPE_SUITE` | `string` | `str` | 1 292 | 0,4201 % |
| `NAME_INCOME_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `NAME_EDUCATION_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `NAME_FAMILY_STATUS` | `string` | `str` | 0 | 0,0000 % |
| `NAME_HOUSING_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `REGION_POPULATION_RELATIVE` | `double` | `float64` | 0 | 0,0000 % |
| `DAYS_BIRTH` | `int64` | `int64` | 0 | 0,0000 % |
| `DAYS_EMPLOYED` | `int64` | `int64` | 0 | 0,0000 % |
| `DAYS_REGISTRATION` | `double` | `float64` | 0 | 0,0000 % |
| `DAYS_ID_PUBLISH` | `int64` | `int64` | 0 | 0,0000 % |
| `OWN_CAR_AGE` | `double` | `float64` | 202 929 | 65,9908 % |
| `FLAG_MOBIL` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_EMP_PHONE` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_WORK_PHONE` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_CONT_MOBILE` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_PHONE` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_EMAIL` | `int64` | `int64` | 0 | 0,0000 % |
| `OCCUPATION_TYPE` | `string` | `str` | 96 391 | 31,3455 % |
| `CNT_FAM_MEMBERS` | `double` | `float64` | 2 | 0,0007 % |
| `REGION_RATING_CLIENT` | `int64` | `int64` | 0 | 0,0000 % |
| `REGION_RATING_CLIENT_W_CITY` | `int64` | `int64` | 0 | 0,0000 % |
| `WEEKDAY_APPR_PROCESS_START` | `string` | `str` | 0 | 0,0000 % |
| `HOUR_APPR_PROCESS_START` | `int64` | `int64` | 0 | 0,0000 % |
| `REG_REGION_NOT_LIVE_REGION` | `int64` | `int64` | 0 | 0,0000 % |
| `REG_REGION_NOT_WORK_REGION` | `int64` | `int64` | 0 | 0,0000 % |
| `LIVE_REGION_NOT_WORK_REGION` | `int64` | `int64` | 0 | 0,0000 % |
| `REG_CITY_NOT_LIVE_CITY` | `int64` | `int64` | 0 | 0,0000 % |
| `REG_CITY_NOT_WORK_CITY` | `int64` | `int64` | 0 | 0,0000 % |
| `LIVE_CITY_NOT_WORK_CITY` | `int64` | `int64` | 0 | 0,0000 % |
| `ORGANIZATION_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `EXT_SOURCE_1` | `double` | `float64` | 173 378 | 56,3811 % |
| `EXT_SOURCE_2` | `double` | `float64` | 660 | 0,2146 % |
| `EXT_SOURCE_3` | `double` | `float64` | 60 965 | 19,8253 % |
| `APARTMENTS_AVG` | `double` | `float64` | 156 061 | 50,7497 % |
| `BASEMENTAREA_AVG` | `double` | `float64` | 179 943 | 58,5160 % |
| `YEARS_BEGINEXPLUATATION_AVG` | `double` | `float64` | 150 007 | 48,7810 % |
| `YEARS_BUILD_AVG` | `double` | `float64` | 204 488 | 66,4978 % |
| `COMMONAREA_AVG` | `double` | `float64` | 214 865 | 69,8723 % |
| `ELEVATORS_AVG` | `double` | `float64` | 163 891 | 53,2960 % |
| `ENTRANCES_AVG` | `double` | `float64` | 154 828 | 50,3488 % |
| `FLOORSMAX_AVG` | `double` | `float64` | 153 020 | 49,7608 % |
| `FLOORSMIN_AVG` | `double` | `float64` | 208 642 | 67,8486 % |
| `LANDAREA_AVG` | `double` | `float64` | 182 590 | 59,3767 % |
| `LIVINGAPARTMENTS_AVG` | `double` | `float64` | 210 199 | 68,3550 % |
| `LIVINGAREA_AVG` | `double` | `float64` | 154 350 | 50,1933 % |
| `NONLIVINGAPARTMENTS_AVG` | `double` | `float64` | 213 514 | 69,4330 % |
| `NONLIVINGAREA_AVG` | `double` | `float64` | 169 682 | 55,1792 % |
| `APARTMENTS_MODE` | `double` | `float64` | 156 061 | 50,7497 % |
| `BASEMENTAREA_MODE` | `double` | `float64` | 179 943 | 58,5160 % |
| `YEARS_BEGINEXPLUATATION_MODE` | `double` | `float64` | 150 007 | 48,7810 % |
| `YEARS_BUILD_MODE` | `double` | `float64` | 204 488 | 66,4978 % |
| `COMMONAREA_MODE` | `double` | `float64` | 214 865 | 69,8723 % |
| `ELEVATORS_MODE` | `double` | `float64` | 163 891 | 53,2960 % |
| `ENTRANCES_MODE` | `double` | `float64` | 154 828 | 50,3488 % |
| `FLOORSMAX_MODE` | `double` | `float64` | 153 020 | 49,7608 % |
| `FLOORSMIN_MODE` | `double` | `float64` | 208 642 | 67,8486 % |
| `LANDAREA_MODE` | `double` | `float64` | 182 590 | 59,3767 % |
| `LIVINGAPARTMENTS_MODE` | `double` | `float64` | 210 199 | 68,3550 % |
| `LIVINGAREA_MODE` | `double` | `float64` | 154 350 | 50,1933 % |
| `NONLIVINGAPARTMENTS_MODE` | `double` | `float64` | 213 514 | 69,4330 % |
| `NONLIVINGAREA_MODE` | `double` | `float64` | 169 682 | 55,1792 % |
| `APARTMENTS_MEDI` | `double` | `float64` | 156 061 | 50,7497 % |
| `BASEMENTAREA_MEDI` | `double` | `float64` | 179 943 | 58,5160 % |
| `YEARS_BEGINEXPLUATATION_MEDI` | `double` | `float64` | 150 007 | 48,7810 % |
| `YEARS_BUILD_MEDI` | `double` | `float64` | 204 488 | 66,4978 % |
| `COMMONAREA_MEDI` | `double` | `float64` | 214 865 | 69,8723 % |
| `ELEVATORS_MEDI` | `double` | `float64` | 163 891 | 53,2960 % |
| `ENTRANCES_MEDI` | `double` | `float64` | 154 828 | 50,3488 % |
| `FLOORSMAX_MEDI` | `double` | `float64` | 153 020 | 49,7608 % |
| `FLOORSMIN_MEDI` | `double` | `float64` | 208 642 | 67,8486 % |
| `LANDAREA_MEDI` | `double` | `float64` | 182 590 | 59,3767 % |
| `LIVINGAPARTMENTS_MEDI` | `double` | `float64` | 210 199 | 68,3550 % |
| `LIVINGAREA_MEDI` | `double` | `float64` | 154 350 | 50,1933 % |
| `NONLIVINGAPARTMENTS_MEDI` | `double` | `float64` | 213 514 | 69,4330 % |
| `NONLIVINGAREA_MEDI` | `double` | `float64` | 169 682 | 55,1792 % |
| `FONDKAPREMONT_MODE` | `string` | `str` | 210 295 | 68,3862 % |
| `HOUSETYPE_MODE` | `string` | `str` | 154 297 | 50,1761 % |
| `TOTALAREA_MODE` | `double` | `float64` | 148 431 | 48,2685 % |
| `WALLSMATERIAL_MODE` | `string` | `str` | 156 341 | 50,8408 % |
| `EMERGENCYSTATE_MODE` | `string` | `str` | 145 755 | 47,3983 % |
| `OBS_30_CNT_SOCIAL_CIRCLE` | `double` | `float64` | 1 021 | 0,3320 % |
| `DEF_30_CNT_SOCIAL_CIRCLE` | `double` | `float64` | 1 021 | 0,3320 % |
| `OBS_60_CNT_SOCIAL_CIRCLE` | `double` | `float64` | 1 021 | 0,3320 % |
| `DEF_60_CNT_SOCIAL_CIRCLE` | `double` | `float64` | 1 021 | 0,3320 % |
| `DAYS_LAST_PHONE_CHANGE` | `double` | `float64` | 1 | 0,0003 % |
| `FLAG_DOCUMENT_2` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_3` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_4` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_5` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_6` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_7` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_8` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_9` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_10` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_11` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_12` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_13` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_14` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_15` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_16` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_17` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_18` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_19` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_20` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_21` | `int64` | `int64` | 0 | 0,0000 % |
| `AMT_REQ_CREDIT_BUREAU_HOUR` | `double` | `float64` | 41 519 | 13,5016 % |
| `AMT_REQ_CREDIT_BUREAU_DAY` | `double` | `float64` | 41 519 | 13,5016 % |
| `AMT_REQ_CREDIT_BUREAU_WEEK` | `double` | `float64` | 41 519 | 13,5016 % |
| `AMT_REQ_CREDIT_BUREAU_MON` | `double` | `float64` | 41 519 | 13,5016 % |
| `AMT_REQ_CREDIT_BUREAU_QRT` | `double` | `float64` | 41 519 | 13,5016 % |
| `AMT_REQ_CREDIT_BUREAU_YEAR` | `double` | `float64` | 41 519 | 13,5016 % |

</details>

<details>
<summary><code>application_test</code> · 121 столбцов</summary>

| Поле | Тип Arrow из Parquet | Тип в pandas | Пропуски | Доля строк |
| :--- | :--- | :--- | ---: | ---: |
| `SK_ID_CURR` | `int64` | `int64` | 0 | 0,0000 % |
| `NAME_CONTRACT_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `CODE_GENDER` | `string` | `str` | 0 | 0,0000 % |
| `FLAG_OWN_CAR` | `string` | `str` | 0 | 0,0000 % |
| `FLAG_OWN_REALTY` | `string` | `str` | 0 | 0,0000 % |
| `CNT_CHILDREN` | `int64` | `int64` | 0 | 0,0000 % |
| `AMT_INCOME_TOTAL` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_CREDIT` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_ANNUITY` | `double` | `float64` | 24 | 0,0492 % |
| `AMT_GOODS_PRICE` | `double` | `float64` | 0 | 0,0000 % |
| `NAME_TYPE_SUITE` | `string` | `str` | 911 | 1,8689 % |
| `NAME_INCOME_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `NAME_EDUCATION_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `NAME_FAMILY_STATUS` | `string` | `str` | 0 | 0,0000 % |
| `NAME_HOUSING_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `REGION_POPULATION_RELATIVE` | `double` | `float64` | 0 | 0,0000 % |
| `DAYS_BIRTH` | `int64` | `int64` | 0 | 0,0000 % |
| `DAYS_EMPLOYED` | `int64` | `int64` | 0 | 0,0000 % |
| `DAYS_REGISTRATION` | `double` | `float64` | 0 | 0,0000 % |
| `DAYS_ID_PUBLISH` | `int64` | `int64` | 0 | 0,0000 % |
| `OWN_CAR_AGE` | `double` | `float64` | 32 312 | 66,2892 % |
| `FLAG_MOBIL` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_EMP_PHONE` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_WORK_PHONE` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_CONT_MOBILE` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_PHONE` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_EMAIL` | `int64` | `int64` | 0 | 0,0000 % |
| `OCCUPATION_TYPE` | `string` | `str` | 15 605 | 32,0142 % |
| `CNT_FAM_MEMBERS` | `double` | `float64` | 0 | 0,0000 % |
| `REGION_RATING_CLIENT` | `int64` | `int64` | 0 | 0,0000 % |
| `REGION_RATING_CLIENT_W_CITY` | `int64` | `int64` | 0 | 0,0000 % |
| `WEEKDAY_APPR_PROCESS_START` | `string` | `str` | 0 | 0,0000 % |
| `HOUR_APPR_PROCESS_START` | `int64` | `int64` | 0 | 0,0000 % |
| `REG_REGION_NOT_LIVE_REGION` | `int64` | `int64` | 0 | 0,0000 % |
| `REG_REGION_NOT_WORK_REGION` | `int64` | `int64` | 0 | 0,0000 % |
| `LIVE_REGION_NOT_WORK_REGION` | `int64` | `int64` | 0 | 0,0000 % |
| `REG_CITY_NOT_LIVE_CITY` | `int64` | `int64` | 0 | 0,0000 % |
| `REG_CITY_NOT_WORK_CITY` | `int64` | `int64` | 0 | 0,0000 % |
| `LIVE_CITY_NOT_WORK_CITY` | `int64` | `int64` | 0 | 0,0000 % |
| `ORGANIZATION_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `EXT_SOURCE_1` | `double` | `float64` | 20 532 | 42,1221 % |
| `EXT_SOURCE_2` | `double` | `float64` | 8 | 0,0164 % |
| `EXT_SOURCE_3` | `double` | `float64` | 8 668 | 17,7827 % |
| `APARTMENTS_AVG` | `double` | `float64` | 23 887 | 49,0050 % |
| `BASEMENTAREA_AVG` | `double` | `float64` | 27 641 | 56,7065 % |
| `YEARS_BEGINEXPLUATATION_AVG` | `double` | `float64` | 22 856 | 46,8899 % |
| `YEARS_BUILD_AVG` | `double` | `float64` | 31 818 | 65,2757 % |
| `COMMONAREA_AVG` | `double` | `float64` | 33 495 | 68,7161 % |
| `ELEVATORS_AVG` | `double` | `float64` | 25 189 | 51,6761 % |
| `ENTRANCES_AVG` | `double` | `float64` | 23 579 | 48,3731 % |
| `FLOORSMAX_AVG` | `double` | `float64` | 23 321 | 47,8438 % |
| `FLOORSMIN_AVG` | `double` | `float64` | 32 466 | 66,6051 % |
| `LANDAREA_AVG` | `double` | `float64` | 28 254 | 57,9641 % |
| `LIVINGAPARTMENTS_AVG` | `double` | `float64` | 32 780 | 67,2493 % |
| `LIVINGAREA_AVG` | `double` | `float64` | 23 552 | 48,3177 % |
| `NONLIVINGAPARTMENTS_AVG` | `double` | `float64` | 33 347 | 68,4125 % |
| `NONLIVINGAREA_AVG` | `double` | `float64` | 26 084 | 53,5122 % |
| `APARTMENTS_MODE` | `double` | `float64` | 23 887 | 49,0050 % |
| `BASEMENTAREA_MODE` | `double` | `float64` | 27 641 | 56,7065 % |
| `YEARS_BEGINEXPLUATATION_MODE` | `double` | `float64` | 22 856 | 46,8899 % |
| `YEARS_BUILD_MODE` | `double` | `float64` | 31 818 | 65,2757 % |
| `COMMONAREA_MODE` | `double` | `float64` | 33 495 | 68,7161 % |
| `ELEVATORS_MODE` | `double` | `float64` | 25 189 | 51,6761 % |
| `ENTRANCES_MODE` | `double` | `float64` | 23 579 | 48,3731 % |
| `FLOORSMAX_MODE` | `double` | `float64` | 23 321 | 47,8438 % |
| `FLOORSMIN_MODE` | `double` | `float64` | 32 466 | 66,6051 % |
| `LANDAREA_MODE` | `double` | `float64` | 28 254 | 57,9641 % |
| `LIVINGAPARTMENTS_MODE` | `double` | `float64` | 32 780 | 67,2493 % |
| `LIVINGAREA_MODE` | `double` | `float64` | 23 552 | 48,3177 % |
| `NONLIVINGAPARTMENTS_MODE` | `double` | `float64` | 33 347 | 68,4125 % |
| `NONLIVINGAREA_MODE` | `double` | `float64` | 26 084 | 53,5122 % |
| `APARTMENTS_MEDI` | `double` | `float64` | 23 887 | 49,0050 % |
| `BASEMENTAREA_MEDI` | `double` | `float64` | 27 641 | 56,7065 % |
| `YEARS_BEGINEXPLUATATION_MEDI` | `double` | `float64` | 22 856 | 46,8899 % |
| `YEARS_BUILD_MEDI` | `double` | `float64` | 31 818 | 65,2757 % |
| `COMMONAREA_MEDI` | `double` | `float64` | 33 495 | 68,7161 % |
| `ELEVATORS_MEDI` | `double` | `float64` | 25 189 | 51,6761 % |
| `ENTRANCES_MEDI` | `double` | `float64` | 23 579 | 48,3731 % |
| `FLOORSMAX_MEDI` | `double` | `float64` | 23 321 | 47,8438 % |
| `FLOORSMIN_MEDI` | `double` | `float64` | 32 466 | 66,6051 % |
| `LANDAREA_MEDI` | `double` | `float64` | 28 254 | 57,9641 % |
| `LIVINGAPARTMENTS_MEDI` | `double` | `float64` | 32 780 | 67,2493 % |
| `LIVINGAREA_MEDI` | `double` | `float64` | 23 552 | 48,3177 % |
| `NONLIVINGAPARTMENTS_MEDI` | `double` | `float64` | 33 347 | 68,4125 % |
| `NONLIVINGAREA_MEDI` | `double` | `float64` | 26 084 | 53,5122 % |
| `FONDKAPREMONT_MODE` | `string` | `str` | 32 797 | 67,2842 % |
| `HOUSETYPE_MODE` | `string` | `str` | 23 619 | 48,4552 % |
| `TOTALAREA_MODE` | `double` | `float64` | 22 624 | 46,4139 % |
| `WALLSMATERIAL_MODE` | `string` | `str` | 23 893 | 49,0173 % |
| `EMERGENCYSTATE_MODE` | `string` | `str` | 22 209 | 45,5625 % |
| `OBS_30_CNT_SOCIAL_CIRCLE` | `double` | `float64` | 29 | 0,0595 % |
| `DEF_30_CNT_SOCIAL_CIRCLE` | `double` | `float64` | 29 | 0,0595 % |
| `OBS_60_CNT_SOCIAL_CIRCLE` | `double` | `float64` | 29 | 0,0595 % |
| `DEF_60_CNT_SOCIAL_CIRCLE` | `double` | `float64` | 29 | 0,0595 % |
| `DAYS_LAST_PHONE_CHANGE` | `double` | `float64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_2` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_3` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_4` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_5` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_6` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_7` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_8` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_9` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_10` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_11` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_12` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_13` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_14` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_15` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_16` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_17` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_18` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_19` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_20` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_DOCUMENT_21` | `int64` | `int64` | 0 | 0,0000 % |
| `AMT_REQ_CREDIT_BUREAU_HOUR` | `double` | `float64` | 6 049 | 12,4097 % |
| `AMT_REQ_CREDIT_BUREAU_DAY` | `double` | `float64` | 6 049 | 12,4097 % |
| `AMT_REQ_CREDIT_BUREAU_WEEK` | `double` | `float64` | 6 049 | 12,4097 % |
| `AMT_REQ_CREDIT_BUREAU_MON` | `double` | `float64` | 6 049 | 12,4097 % |
| `AMT_REQ_CREDIT_BUREAU_QRT` | `double` | `float64` | 6 049 | 12,4097 % |
| `AMT_REQ_CREDIT_BUREAU_YEAR` | `double` | `float64` | 6 049 | 12,4097 % |

</details>

<details>
<summary><code>bureau</code> · 17 столбцов</summary>

| Поле | Тип Arrow из Parquet | Тип в pandas | Пропуски | Доля строк |
| :--- | :--- | :--- | ---: | ---: |
| `SK_ID_CURR` | `int64` | `int64` | 0 | 0,0000 % |
| `SK_ID_BUREAU` | `int64` | `int64` | 0 | 0,0000 % |
| `CREDIT_ACTIVE` | `string` | `str` | 0 | 0,0000 % |
| `CREDIT_CURRENCY` | `string` | `str` | 0 | 0,0000 % |
| `DAYS_CREDIT` | `int64` | `int64` | 0 | 0,0000 % |
| `CREDIT_DAY_OVERDUE` | `int64` | `int64` | 0 | 0,0000 % |
| `DAYS_CREDIT_ENDDATE` | `double` | `float64` | 105 553 | 6,1496 % |
| `DAYS_ENDDATE_FACT` | `double` | `float64` | 633 653 | 36,9170 % |
| `AMT_CREDIT_MAX_OVERDUE` | `double` | `float64` | 1 124 488 | 65,5133 % |
| `CNT_CREDIT_PROLONG` | `int64` | `int64` | 0 | 0,0000 % |
| `AMT_CREDIT_SUM` | `double` | `float64` | 13 | 0,0008 % |
| `AMT_CREDIT_SUM_DEBT` | `double` | `float64` | 257 669 | 15,0119 % |
| `AMT_CREDIT_SUM_LIMIT` | `double` | `float64` | 591 780 | 34,4774 % |
| `AMT_CREDIT_SUM_OVERDUE` | `double` | `float64` | 0 | 0,0000 % |
| `CREDIT_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `DAYS_CREDIT_UPDATE` | `int64` | `int64` | 0 | 0,0000 % |
| `AMT_ANNUITY` | `double` | `float64` | 1 226 791 | 71,4735 % |

</details>

<details>
<summary><code>bureau_balance</code> · 3 столбцов</summary>

| Поле | Тип Arrow из Parquet | Тип в pandas | Пропуски | Доля строк |
| :--- | :--- | :--- | ---: | ---: |
| `SK_ID_BUREAU` | `int64` | `int64` | 0 | 0,0000 % |
| `MONTHS_BALANCE` | `int64` | `int64` | 0 | 0,0000 % |
| `STATUS` | `string` | `str` | 0 | 0,0000 % |

</details>

<details>
<summary><code>previous_application</code> · 37 столбцов</summary>

| Поле | Тип Arrow из Parquet | Тип в pandas | Пропуски | Доля строк |
| :--- | :--- | :--- | ---: | ---: |
| `SK_ID_PREV` | `int64` | `int64` | 0 | 0,0000 % |
| `SK_ID_CURR` | `int64` | `int64` | 0 | 0,0000 % |
| `NAME_CONTRACT_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `AMT_ANNUITY` | `double` | `float64` | 372 235 | 22,2867 % |
| `AMT_APPLICATION` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_CREDIT` | `double` | `float64` | 1 | < 0,0001 % |
| `AMT_DOWN_PAYMENT` | `double` | `float64` | 895 844 | 53,6365 % |
| `AMT_GOODS_PRICE` | `double` | `float64` | 385 515 | 23,0818 % |
| `WEEKDAY_APPR_PROCESS_START` | `string` | `str` | 0 | 0,0000 % |
| `HOUR_APPR_PROCESS_START` | `int64` | `int64` | 0 | 0,0000 % |
| `FLAG_LAST_APPL_PER_CONTRACT` | `string` | `str` | 0 | 0,0000 % |
| `NFLAG_LAST_APPL_IN_DAY` | `int64` | `int64` | 0 | 0,0000 % |
| `RATE_DOWN_PAYMENT` | `double` | `float64` | 895 844 | 53,6365 % |
| `RATE_INTEREST_PRIMARY` | `double` | `float64` | 1 664 263 | 99,6437 % |
| `RATE_INTEREST_PRIVILEGED` | `double` | `float64` | 1 664 263 | 99,6437 % |
| `NAME_CASH_LOAN_PURPOSE` | `string` | `str` | 0 | 0,0000 % |
| `NAME_CONTRACT_STATUS` | `string` | `str` | 0 | 0,0000 % |
| `DAYS_DECISION` | `int64` | `int64` | 0 | 0,0000 % |
| `NAME_PAYMENT_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `CODE_REJECT_REASON` | `string` | `str` | 0 | 0,0000 % |
| `NAME_TYPE_SUITE` | `string` | `str` | 820 405 | 49,1198 % |
| `NAME_CLIENT_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `NAME_GOODS_CATEGORY` | `string` | `str` | 0 | 0,0000 % |
| `NAME_PORTFOLIO` | `string` | `str` | 0 | 0,0000 % |
| `NAME_PRODUCT_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `CHANNEL_TYPE` | `string` | `str` | 0 | 0,0000 % |
| `SELLERPLACE_AREA` | `int64` | `int64` | 0 | 0,0000 % |
| `NAME_SELLER_INDUSTRY` | `string` | `str` | 0 | 0,0000 % |
| `CNT_PAYMENT` | `double` | `float64` | 372 230 | 22,2864 % |
| `NAME_YIELD_GROUP` | `string` | `str` | 0 | 0,0000 % |
| `PRODUCT_COMBINATION` | `string` | `str` | 346 | 0,0207 % |
| `DAYS_FIRST_DRAWING` | `double` | `float64` | 673 065 | 40,2981 % |
| `DAYS_FIRST_DUE` | `double` | `float64` | 673 065 | 40,2981 % |
| `DAYS_LAST_DUE_1ST_VERSION` | `double` | `float64` | 673 065 | 40,2981 % |
| `DAYS_LAST_DUE` | `double` | `float64` | 673 065 | 40,2981 % |
| `DAYS_TERMINATION` | `double` | `float64` | 673 065 | 40,2981 % |
| `NFLAG_INSURED_ON_APPROVAL` | `double` | `float64` | 673 065 | 40,2981 % |

</details>

<details>
<summary><code>POS_CASH_balance</code> · 8 столбцов</summary>

| Поле | Тип Arrow из Parquet | Тип в pandas | Пропуски | Доля строк |
| :--- | :--- | :--- | ---: | ---: |
| `SK_ID_PREV` | `int64` | `int64` | 0 | 0,0000 % |
| `SK_ID_CURR` | `int64` | `int64` | 0 | 0,0000 % |
| `MONTHS_BALANCE` | `int64` | `int64` | 0 | 0,0000 % |
| `CNT_INSTALMENT` | `double` | `float64` | 26 071 | 0,2607 % |
| `CNT_INSTALMENT_FUTURE` | `double` | `float64` | 26 087 | 0,2608 % |
| `NAME_CONTRACT_STATUS` | `string` | `str` | 0 | 0,0000 % |
| `SK_DPD` | `int64` | `int64` | 0 | 0,0000 % |
| `SK_DPD_DEF` | `int64` | `int64` | 0 | 0,0000 % |

</details>

<details>
<summary><code>credit_card_balance</code> · 23 столбцов</summary>

| Поле | Тип Arrow из Parquet | Тип в pandas | Пропуски | Доля строк |
| :--- | :--- | :--- | ---: | ---: |
| `SK_ID_PREV` | `int64` | `int64` | 0 | 0,0000 % |
| `SK_ID_CURR` | `int64` | `int64` | 0 | 0,0000 % |
| `MONTHS_BALANCE` | `int64` | `int64` | 0 | 0,0000 % |
| `AMT_BALANCE` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_CREDIT_LIMIT_ACTUAL` | `int64` | `int64` | 0 | 0,0000 % |
| `AMT_DRAWINGS_ATM_CURRENT` | `double` | `float64` | 749 816 | 19,5249 % |
| `AMT_DRAWINGS_CURRENT` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_DRAWINGS_OTHER_CURRENT` | `double` | `float64` | 749 816 | 19,5249 % |
| `AMT_DRAWINGS_POS_CURRENT` | `double` | `float64` | 749 816 | 19,5249 % |
| `AMT_INST_MIN_REGULARITY` | `double` | `float64` | 305 236 | 7,9482 % |
| `AMT_PAYMENT_CURRENT` | `double` | `float64` | 767 988 | 19,9981 % |
| `AMT_PAYMENT_TOTAL_CURRENT` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_RECEIVABLE_PRINCIPAL` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_RECIVABLE` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_TOTAL_RECEIVABLE` | `double` | `float64` | 0 | 0,0000 % |
| `CNT_DRAWINGS_ATM_CURRENT` | `double` | `float64` | 749 816 | 19,5249 % |
| `CNT_DRAWINGS_CURRENT` | `int64` | `int64` | 0 | 0,0000 % |
| `CNT_DRAWINGS_OTHER_CURRENT` | `double` | `float64` | 749 816 | 19,5249 % |
| `CNT_DRAWINGS_POS_CURRENT` | `double` | `float64` | 749 816 | 19,5249 % |
| `CNT_INSTALMENT_MATURE_CUM` | `double` | `float64` | 305 236 | 7,9482 % |
| `NAME_CONTRACT_STATUS` | `string` | `str` | 0 | 0,0000 % |
| `SK_DPD` | `int64` | `int64` | 0 | 0,0000 % |
| `SK_DPD_DEF` | `int64` | `int64` | 0 | 0,0000 % |

</details>

<details>
<summary><code>installments_payments</code> · 8 столбцов</summary>

| Поле | Тип Arrow из Parquet | Тип в pandas | Пропуски | Доля строк |
| :--- | :--- | :--- | ---: | ---: |
| `SK_ID_PREV` | `int64` | `int64` | 0 | 0,0000 % |
| `SK_ID_CURR` | `int64` | `int64` | 0 | 0,0000 % |
| `NUM_INSTALMENT_VERSION` | `double` | `float64` | 0 | 0,0000 % |
| `NUM_INSTALMENT_NUMBER` | `int64` | `int64` | 0 | 0,0000 % |
| `DAYS_INSTALMENT` | `double` | `float64` | 0 | 0,0000 % |
| `DAYS_ENTRY_PAYMENT` | `double` | `float64` | 2 905 | 0,0214 % |
| `AMT_INSTALMENT` | `double` | `float64` | 0 | 0,0000 % |
| `AMT_PAYMENT` | `double` | `float64` | 2 905 | 0,0214 % |

</details>


### 1.5. Особенности источника

- `TARGET` содержится в обучающей части. Разделение на обучающую и тестовую части определяется именами таблиц.
- В версии на Hugging Face в `application_train_dated` добавлено поле `application_date`. Его происхождение в карточке не описано. Для временных показателей пригодны документированные относительные поля `DAYS_*` и `MONTHS_BALANCE`.
- Данные описывают потребительское кредитование. Для проектных расчётов по залогам, поручителям и чистой прибыли потребуются дополнительные учебные данные. Их следует пометить как синтетические и учитывать отдельно от исходного датасета.

### 1.6. Загрузка файлов

Из корня репозитория скачайте закреплённую версию в соседнюю папку:

```bash
python -m pip install huggingface_hub
hf download mohameddhameem/home-credit-default-risk --repo-type dataset --revision 0c3a5ef31b39190ca2ac649d79b42c7f5b078227 --include "*/*.parquet" --exclude "sample_submission/*" --local-dir "../datasets/home-credit"
```

Для проверки обработайте все файлы каждой таблицы, сложив по файлам число строк и значения `frame.isna().sum()`. Размер пакета при чтении может быть любым. При чтении всего файла подходящая команда — `pandas.read_parquet`.

## 2. Описание предметной области

*(Написать 5–10 связных предложений: какую бизнес-область описывает датасет, какие процессы автоматизируются, кто пользователи системы, какие управленческие/аналитические решения принимаются на основе данных.)*

## 3. Выделение сущностей и нормализация — черновик Дня 1

| № | Таблица | Что хранится | Первичный ключ | Внешние ключи и источник |
| ---: | :--- | :--- | :--- | :--- |
| 1 | `borrowers` | Учебные профили заявителей и их признаки на момент подачи заявки. | `borrower_id` | Производный ключ на основе `SK_ID_CURR` из обеих таблиц текущих заявок. |
| 2 | `loan_types` | Справочник видов кредитных продуктов Home Credit и кредитного бюро. | `loan_type_id` | `NAME_CONTRACT_TYPE` и `CREDIT_TYPE` с признаком источника. |
| 3 | `loan_applications` | Текущие заявки со сведениями об условиях кредита и целевым признаком, если он доступен. | `application_id` (`SK_ID_CURR`) | `borrower_id`, `loan_type_id`; `application_train_dated`, `application_test`. |
| 4 | `previous_applications` | История предыдущих заявок с суммами, решениями и относительными датами. | `previous_application_id` (`SK_ID_PREV`) | `application_id`, `loan_type_id`; `previous_application`. |
| 5 | `loans` | Договоры Home Credit, для которых в источнике есть сведения о платежах или состоянии счёта. | `loan_id` | `previous_application_id`, `borrower_id`, `loan_type_id`; история по `SK_ID_PREV`. |
| 6 | `bureau_loans` | Сведения о кредитах из бюро, включая статус, объём долга и просрочку. | `bureau_loan_id` (`SK_ID_BUREAU`) | `application_id`, `loan_type_id`; `bureau`. |
| 7 | `bureau_monthly_statuses` | Ежемесячные состояния каждого кредита из бюро. | `bureau_monthly_status_id` | `bureau_loan_id`; `bureau_balance`. |
| 8 | `payments` | Плановые взносы и сведения о фактических платежах с относительными датами. | `payment_id` | `loan_id`; `installments_payments`. Отдельный ключ позволяет сохранить несколько записей на один номер взноса. |
| 9 | `pos_cash_monthly_balances` | Состояние POS- и наличных кредитов по месяцам, включая оставшиеся взносы и дни просрочки. | `pos_cash_balance_id` | `loan_id`; `POS_CASH_balance`. |
| 10 | `card_monthly_balances` | Ежемесячные остатки и лимиты по кредитным картам. | `card_balance_id` | `loan_id`; `credit_card_balance`. |
| 11 | `collaterals` | Учебные записи о виде, оценочной стоимости и дате оценки залога. | `collateral_id` | `loan_id`; генерируется при загрузке поверх договоров из источника. |
| 12 | `guarantors` | Учебные профили поручителей с синтетическими идентификаторами. | `guarantor_id` | Генерируются при загрузке для части договоров. |
| 13 | `loan_guarantors` | Связь между договорами и их учебными поручителями. | `(loan_id, guarantor_id)` | Генерируется при загрузке на основе `loan_id` и синтетического `guarantor_id`. |
| 14 | `financial_reports` | Учебная годовая отчётность с выручкой и чистой прибылью для проектных запросов. | `report_id` | `borrower_id`; генерируется при загрузке на основе профилей из источника, с учебным отчётным периодом. |

`SK_ID_CURR` идентифицирует заявку. Связать несколько заявок с одним и тем же человеком по этому полю нельзя, поэтому `borrower_id` в черновике относится к учебному профилю на уровне заявки. Перед созданием DDL нужно проверить уникальность ключей и покрытие связей между файлами. Строки с отсутствующим родительским ключом можно сохранить в промежуточном слое до разбора. Синтетические записи отмечаются признаком происхождения `synthetic`.

## 4. Карта данных

| Источник данных | Сущность | Атрибут | Тип данных | Пример значения | Обязательность | Уникальность | Примечание |
| :--- | :--- | :--- | :--- | :--- | :-: | :-: | :--- |
| `[CSV / Справочник]` | `borrowers` | `borrower_id` | `BIGSERIAL` | `100452` | Да | Да | Открытые (тех. ID) |
| `[CSV]` | `borrowers` | `full_name` | `VARCHAR(255)` | `Иванов И.И.` | Да | Нет | ПДн (152-ФЗ) |
| `[CSV]` | `borrowers` | `tax_id` | `VARCHAR(12)` | `770123456789` | Да | Да | ПДн (152-ФЗ) |
| `[CSV]` | `loans` | `principal_amount` | `NUMERIC(15,2)` | `1500000.00` | Да | Нет | Коммерческая тайна |

*(Заполните для всех ключевых атрибутов всех 8+ сущностей.)*

## 5. Классификация данных

- **Персональные данные (152-ФЗ):** `[перечислить конкретные таблицы и колонки]`
- **Коммерческая тайна (98-ФЗ / 149-ФЗ):** `[перечислить конкретные таблицы и колонки]`
- **Открытые данные:** `[перечислить справочники и нечувствительные атрибуты]`
