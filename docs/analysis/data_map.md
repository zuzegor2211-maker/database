# Анализ предметной области и карта данных (Этап 1)

> **Ответственный:** Аналитик.

## 1. Источник датасета

Выбрал **Home Credit Default Risk**. В датасете есть заявки на кредиты, данные из кредитного бюро и история платежей.

- Скачал 13 файлов Parquet. Они занимают 1 197 705 099 байт.
- Проверил **58 489 893 строк** в восьми таблицах. Шаблон `sample_submission` в подсчёт не включал.
- Версия датасета: `0c3a5ef31b39190ca2ac649d79b42c7f5b078227`.
- [Home Credit Default Risk на Kaggle](https://www.kaggle.com/competitions/home-credit-default-risk/data) · [Parquet-снимок на Hugging Face](https://huggingface.co/datasets/mohameddhameem/home-credit-default-risk/tree/0c3a5ef31b39190ca2ac649d79b42c7f5b078227)
- [Описание полей](https://huggingface.co/datasets/Rohanerk/home-credit-default-risk/blob/main/HomeCredit_columns_description.csv)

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

Для связи таблиц пригодятся три поля. `SK_ID_CURR` указывает на текущую заявку, `SK_ID_PREV` на предыдущую заявку в Home Credit, а `SK_ID_BUREAU` на кредит из бюро.

### 1.2. Типы столбцов и пропуски

Проверил все строки, читая Parquet частями по 100 000 строк через PyArrow. В pandas считал строки через `len(frame)`, смотрел типы через `frame.dtypes` и считал пропуски через `frame.isna().sum()`. Процент пропусков рассчитан от числа строк в каждой таблице. Значения вроде `XNA` оставил как есть. Если тип поля отличался в разных частях файла, привёл оба варианта.

### 1.3. Поля для проектирования

Отобрал 29 полей, которые пригодятся для оценки риска, расчёта долга и связи таблиц. Поля с пропусками больше 80 % в этот список не включал. Поле `TARGET` есть только в обучающей части.

| Таблица | Поля для первой версии схемы | Максимальная доля пропусков среди выбранных полей |
| :--- | :--- | :--- |
| `application_train_dated` | `SK_ID_CURR`, `NAME_CONTRACT_TYPE`, `AMT_INCOME_TOTAL`, `AMT_CREDIT`, `TARGET`, `DAYS_BIRTH`, `NAME_INCOME_TYPE` | 0 % |
| `previous_application` | `SK_ID_PREV`, `NAME_CONTRACT_STATUS`, `AMT_APPLICATION`, `DAYS_DECISION` | 0 % |
| `bureau` | `SK_ID_BUREAU`, `CREDIT_ACTIVE`, `CREDIT_TYPE`, `DAYS_CREDIT`, `AMT_CREDIT_SUM`, `AMT_CREDIT_SUM_DEBT`, `AMT_CREDIT_SUM_OVERDUE` | `AMT_CREDIT_SUM_DEBT` (15,0119 %) |
| `bureau_balance` | `MONTHS_BALANCE`, `STATUS` | 0 % |
| `POS_CASH_balance` | `SK_DPD`, `CNT_INSTALMENT_FUTURE` | `CNT_INSTALMENT_FUTURE` (0,2608 %) |
| `credit_card_balance` | `AMT_BALANCE`, `AMT_CREDIT_LIMIT_ACTUAL` | 0 % |
| `installments_payments` | `NUM_INSTALMENT_NUMBER`, `DAYS_INSTALMENT`, `DAYS_ENTRY_PAYMENT`, `AMT_INSTALMENT`, `AMT_PAYMENT` | `DAYS_ENTRY_PAYMENT` (0,0214 %) |

- **Данные заявителя.** `DAYS_BIRTH`, `NAME_INCOME_TYPE`, `AMT_INCOME_TOTAL` и связанные записи по `SK_ID_CURR` могут быть персональными данными, если по ним можно определить человека. В учебной базе ограничу доступ к таким полям. [Статья 3 152-ФЗ](https://mintrud.gov.ru/docs/laws/130)
- **Данные по кредитам.** К суммам, лимитам, платежам и `TARGET` в учебной базе тоже нужен ограниченный доступ. В реальном банке коммерческая тайна зависит от того, введён ли для этих сведений такой режим. [Статья 3 98-ФЗ](https://rospatent.gov.ru/ru/documents/fed-zakon-98-29072004/download#page=1)
- **Справочники.** Типы кредитов и статусы можно хранить отдельно от заявок, договоров и платежей.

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
- В версии на Hugging Face есть поле `application_date`, но в описании не указано, откуда оно взялось. Для расчётов по времени буду использовать `DAYS_*` и `MONTHS_BALANCE`.
- Для запросов про залоги, поручителей и чистую прибыль добавлю учебные данные и помечу их как синтетические.

### 1.6. Загрузка файлов

Из корня репозитория скачайте закреплённую версию в соседнюю папку:

```bash
python -m pip install huggingface_hub
hf download mohameddhameem/home-credit-default-risk --repo-type dataset --revision 0c3a5ef31b39190ca2ac649d79b42c7f5b078227 --include "*/*.parquet" --exclude "sample_submission/*" --local-dir "../datasets/home-credit"
```

Для повторной проверки можно читать файлы через `pandas.read_parquet` и складывать число строк и пропусков по файлам. Большие файлы удобнее проверять частями.

## 2. Описание предметной области

Проект про потребительские кредиты и проверку кредитного риска. Из Home Credit берём текущие и прошлые заявки, данные кредитного бюро, графики и историю платежей. Python загружает файлы, сверяет ключи и складывает данные в связанные таблицы PostgreSQL. Оператор работает с заявками и договорами, а аналитик смотрит задолженность, просрочку и долю проблемных заявок. Кредитный комитет использует сводки, чтобы сравнить нагрузку и размер обеспечения перед принятием решения. Администратор настраивает права и проверяет журнал изменений. Для учебных расчётов по залогам, поручителям, выручке и прибыли отдельно добавляем синтетические записи.

- [ER-диаграмма](../diagrams/er_diagram.png)
- [Схема потоков данных](data_flow.png)

## 3. Таблицы и связи в 3НФ

В предметной модели 16 таблиц. `audit_log` добавлен отдельно как служебный журнал администратора. В таблице ниже `1:N` означает, что одна родительская запись может иметь от нуля до многих дочерних. В связи `1:0..1` дочерний ключ уникален. Все FK обязательны на стороне дочерней записи.

| Таблица | Что хранится | PK | FK и мощность от родителя к этой таблице |
| :--- | :--- | :--- | :--- |
| `borrowers` | Профили заёмщиков. Для исторических данных создаётся учебный профиль на заявку. | `borrower_id` | нет |
| `loan_types` | Справочник кредитных продуктов. Названия из разных источников хранятся отдельно. | `loan_type_id` | нет |
| `loan_applications` | Заявки из обучающей и тестовой частей и данные на момент подачи. | `application_id` | `borrower_id` → `borrowers.borrower_id` (1:N)<br>`loan_type_id` → `loan_types.loan_type_id` (1:N) |
| `previous_applications` | Предыдущие заявки Home Credit, в том числе отменённые и отклонённые. | `previous_application_id` | `application_id` → `loan_applications.application_id` (1:N)<br>`loan_type_id` → `loan_types.loan_type_id` (1:N) |
| `loans` | Договоры Home Credit с подтверждением факта кредита по истории, а также учебные и новые договоры. | `loan_id` | `borrower_id` → `borrowers.borrower_id` (1:N)<br>`loan_type_id` → `loan_types.loan_type_id` (1:N) |
| `loan_origins` | Связь импортированного договора с исходной предыдущей заявкой. | `loan_id` | `loan_id` → `loans.loan_id` (1:0..1)<br>`previous_application_id` → `previous_applications.previous_application_id` (1:0..1) |
| `bureau_loans` | История кредитов из бюро, включая суммы долга и просрочки. | `bureau_loan_id` | `application_id` → `loan_applications.application_id` (1:N)<br>`loan_type_id` → `loan_types.loan_type_id` (1:N) |
| `bureau_monthly_statuses` | Месячный статус кредита из бюро. | `bureau_loan_id, month_offset` | `bureau_loan_id` → `bureau_loans.bureau_loan_id` (1:N) |
| `pos_cash_monthly_balances` | Месячные данные о POS- и наличных кредитах. | `loan_id, month_offset` | `loan_id` → `loans.loan_id` (1:N) |
| `card_monthly_balances` | Месячные остатки, лимиты и дни просрочки по кредитным картам. | `loan_id, month_offset` | `loan_id` → `loans.loan_id` (1:N) |
| `loan_installments` | Плановые взносы по версиям графика. У взноса может быть несколько платежей. | `installment_id` | `loan_id` → `loans.loan_id` (1:N) |
| `payments` | Фактические записи о платежах по плановому взносу. | `payment_id` | `installment_id` → `loan_installments.installment_id` (1:N) |
| `collaterals` | Оценки залога для учебных договоров. | `collateral_id` | `loan_id` → `loans.loan_id` (1:N) |
| `guarantors` | Профили поручителей с учебными именами. | `guarantor_id` | нет |
| `loan_guarantors` | Связь M:N между договорами и поручителями. | `loan_id, guarantor_id` | `loan_id` → `loans.loan_id` (1:N)<br>`guarantor_id` → `guarantors.guarantor_id` (1:N) |
| `financial_reports` | Годовая учебная отчётность с выручкой и чистой прибылью. | `report_id` | `borrower_id` → `borrowers.borrower_id` (1:N) |
| `audit_log` | Служебный журнал изменений. Совпадает с каркасом администратора. | `audit_id` | нет |

### 3.1. Почему схема в 3НФ

- Тип кредита хранится в справочнике. Заявки и договоры ссылаются на его ключ. Сведения о заёмщике хранятся отдельно, а доход и возраст на момент заявки относятся к конкретной заявке.
- Заявка, договор и его исходный номер хранятся отдельно. `loan_origins` связывает предыдущую заявку с договором, если договор подтверждён историей. Кредиты из бюро остаются отдельным источником.
- Состояние по месяцам зависит от пары «договор + месяц». Сумма и срок взноса зависят от договора, версии графика и номера взноса. Фактические платежи ссылаются на взнос, поэтому его плановая сумма не дублируется для каждого платежа.
- Договоры и поручители связаны M:N через `loan_guarantors`. Сумма поручительства зависит от всей пары ключей. `revenue` и `net_profit` относятся к паре `borrower_id`, `report_year`, а оценка залога хранится отдельно от договора.

### 3.2. Типы и ограничения для schema.sql

- `BIGSERIAL` используется для внутренних ключей больших таблиц, `SMALLSERIAL` для небольшого справочника, `BIGINT` для исходных идентификаторов. FK указывает на целочисленный тип ключа без автоинкремента.
- Суммы из источника храним в `NUMERIC(16,3)`: в платежах и остатках реально есть дробные значения с третьим знаком. Для операционных остатков и учебных сумм с точностью до сотых подходит `NUMERIC(15,2)`. При переводе из Parquet используем десятичные значения и сверяем точность. Исторический баланс и чистая прибыль могут быть отрицательными.
- `DATE` используется там, где известна календарная дата, `TIMESTAMPTZ` для времени аудита, `SMALLINT` или `INTEGER` для относительных месяцев и дней. Код валюты бюро анонимизирован. Суммы разных валют не складываем.
- `PRIMARY KEY`, `FOREIGN KEY`, `NOT NULL`, `UNIQUE` и ограничения `CHECK` указаны ниже. FK по умолчанию с `ON DELETE NO ACTION`. Для запросов по заёмщику нужен индекс `CREATE INDEX idx_loans_borrower_id ON loans (borrower_id);` на B-tree. Составные PK месячных таблиц уже индексируют ключ кредита первым полем.

Ограничения, которые проверяют несколько полей одной строки:

- `loan_applications`: `CHECK ((source_split = 'train') = (target IS NOT NULL))`.
- `loans`: `CHECK (data_origin = 'home_credit' OR principal_amount IS NOT NULL)`.

### 3.3. Правила загрузки

1. Создать один импортный профиль на `SK_ID_CURR` и загрузить заявку в одной транзакции. При повторном импорте переиспользовать `borrower_id` существующей заявки. В исходнике это номер заявки, поэтому по нему нельзя объединить разные заявки человека. `application_date` из зеркала не используем как подтверждённую дату выдачи. Прямые идентификаторы для исторических профилей остаются `NULL`.
2. Загрузить предыдущие заявки и кредиты из бюро по `SK_ID_CURR`. В проверенной версии `SK_ID_CURR` в объединённых текущих заявках, `SK_ID_PREV` в предыдущих заявках и `SK_ID_BUREAU` в бюро уникальны. У предыдущих заявок и кредитов из бюро есть родительская текущая заявка. Во всех трёх месячных таблицах пары «исходный ID + месяц» уникальны.
3. Создавать исторический договор по `SK_ID_PREV`, если есть родительская заявка и подтверждение в месячной истории или фактический платёж. Если сумма выдачи, ставка, дата или остаток неизвестны, оставлять `NULL`. Статус без надёжного подтверждения ставить `UNKNOWN`. Плановый и весь фактически уплаченный взнос могут включать проценты, поэтому по их разности остаток основного долга не вычисляем.
4. Для графика объединять строки по `(loan_id, installment_version, installment_number)`. В текущем снимке нет конфликтов плановой даты и суммы для этого ключа. У 653 483 строк ключ графика встречается повторно. В `payments` сохранять каждую строку с фактом платежа, включая частичные платежи. У 2 905 исходных строк одновременно отсутствуют дата и сумма платежа. Для них загружается только план, если есть договор. При повторном импорте той же версии использовать номер файла и строки как ключ записи платежа.
5. Строки без родителя сохранять с ключом, именем файла и номером строки в локальном отчёте загрузки. В нормализованные таблицы их загружаем после исправления связи. Ниже число таких строк до отбора и проверки остальных ограничений.

| Исходная таблица | Отсутствующий родитель | Строк без родителя |
| :--- | :--- | :--- |
| `bureau_balance` | `bureau.SK_ID_BUREAU` | 3 120 184 |
| `POS_CASH_balance` | `previous_application.SK_ID_PREV` | 340 561 |
| `credit_card_balance` | `previous_application.SK_ID_PREV` | 1 082 816 |
| `installments_payments` | `previous_application.SK_ID_PREV` | 1 250 826 |

6. Залоги, поручительства и финансовые отчёты генерировать только для выбранных учебных сценариев и помечать `synthetic`. Для отчётности нужен `borrower_id` из учебных профилей, для залогов и поручительств `loan_id` из договоров. Доход из заявки не подставлять вместо выручки или чистой прибыли. Для проверки лимита в 50 % использовать выручку за предыдущий год и суммы в одной учебной валюте. Межтабличные правила и аудит реализуются в `triggers_functions.sql`, поскольку `CHECK` проверяет поля одной строки. [Ограничения PostgreSQL](https://www.postgresql.org/docs/16/ddl-constraints.html)

## 4. Карта данных

В таблице 94 полей. В колонке «Уникальность» указана уникальность отдельного поля. Для составных ключей набор полей указан в примечании. Примеры условные. Для nullable-полей проверка `CHECK` допускает `NULL`, если отдельно не указано другое условие.

| Источник данных | Сущность | Атрибут | Тип данных | Пример значения | Обязательность | Уникальность | Примечание |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Генерация ключа в БД | `borrowers` | `borrower_id` | `BIGSERIAL` | `1001` | Да | Да | Служебный ключ. PK |
| Операционный ввод / учебная генерация | `borrowers` | `full_name` | `VARCHAR(255)` | `Учебный клиент 001` | Нет | Нет | ПДн. `CHECK (btrim(full_name) <> '')` |
| Операционный ввод, для датасета NULL | `borrowers` | `tax_id` | `VARCHAR(12)` | `NULL` | Нет | Да | ПДн. UNIQUE для заполненных значений, NULL может повторяться. `CHECK (tax_id ~ '^[0-9]{12}$')` |
| Генерация ключа в БД | `loan_types` | `loan_type_id` | `SMALLSERIAL` | `1` | Да | Да | Открытые. PK |
| Метка источника при загрузке | `loan_types` | `source_system` | `VARCHAR(12)` | `home_credit` | Да | Нет | Открытые. часть UNIQUE `(source_system, type_name)`. `CHECK (source_system IN ('home_credit', 'bureau', 'operational'))` |
| NAME_CONTRACT_TYPE / bureau.CREDIT_TYPE | `loan_types` | `type_name` | `VARCHAR(100)` | `Cash loans` | Да | Нет | Открытые. часть UNIQUE `(source_system, type_name)`. `CHECK (btrim(type_name) <> '')` |
| application_train_dated / application_test: SK_ID_CURR | `loan_applications` | `application_id` | `BIGINT` | `100002` | Да | Да | Служебный ключ. PK. `CHECK (application_id > 0)` |
| Связь с созданным профилем | `loan_applications` | `borrower_id` | `BIGINT` | `1001` | Да | Нет | Служебный ключ. FK → `borrowers.borrower_id` |
| application_train_dated / application_test: NAME_CONTRACT_TYPE | `loan_applications` | `loan_type_id` | `SMALLINT` | `1` | Да | Нет | Открытые. FK → `loan_types.loan_type_id` |
| application_train_dated / application_test: DAYS_BIRTH | `loan_applications` | `birth_day_offset` | `INTEGER` | `-9461` | Да | Нет | ПДн. `CHECK (birth_day_offset < 0)` |
| application_train_dated / application_test: NAME_INCOME_TYPE | `loan_applications` | `income_type` | `VARCHAR(50)` | `Working` | Да | Нет | ПДн. `CHECK (btrim(income_type) <> '')` |
| application_train_dated / application_test: AMT_INCOME_TOTAL | `loan_applications` | `declared_income` | `NUMERIC(16,3)` | `202500.000` | Да | Нет | ПДн. `CHECK (declared_income >= 0)` |
| application_train_dated / application_test: AMT_CREDIT | `loan_applications` | `credit_amount` | `NUMERIC(16,3)` | `406597.500` | Да | Нет | Финансовые сведения. `CHECK (credit_amount > 0)` |
| application_train_dated / application_test: AMT_ANNUITY | `loan_applications` | `annuity_amount` | `NUMERIC(16,3)` | `24700.500` | Нет | Нет | Финансовые сведения. `CHECK (annuity_amount >= 0)` |
| Имя исходной таблицы | `loan_applications` | `source_split` | `VARCHAR(5)` | `train` | Да | Нет | Открытые. `CHECK (source_split IN ('train', 'test'))` |
| application_train_dated.TARGET | `loan_applications` | `target` | `BOOLEAN` | `true` | Нет | Нет | Финансовые сведения |
| previous_application.SK_ID_PREV | `previous_applications` | `previous_application_id` | `BIGINT` | `1000001` | Да | Да | Служебный ключ. PK. `CHECK (previous_application_id > 0)` |
| previous_application.SK_ID_CURR | `previous_applications` | `application_id` | `BIGINT` | `100002` | Да | Нет | Служебный ключ. FK → `loan_applications.application_id` |
| previous_application.NAME_CONTRACT_TYPE | `previous_applications` | `loan_type_id` | `SMALLINT` | `1` | Да | Нет | Открытые. FK → `loan_types.loan_type_id` |
| previous_application.AMT_APPLICATION | `previous_applications` | `requested_amount` | `NUMERIC(16,3)` | `200000.000` | Да | Нет | Финансовые сведения. `CHECK (requested_amount >= 0)` |
| previous_application.AMT_CREDIT | `previous_applications` | `credit_amount` | `NUMERIC(16,3)` | `180000.000` | Нет | Нет | Финансовые сведения. `CHECK (credit_amount >= 0)` |
| previous_application.NAME_CONTRACT_STATUS | `previous_applications` | `application_status` | `VARCHAR(24)` | `Approved` | Да | Нет | Финансовые сведения. `CHECK (application_status IN ('Approved', 'Canceled', 'Refused', 'Unused offer'))` |
| previous_application.DAYS_DECISION | `previous_applications` | `decision_day_offset` | `INTEGER` | `-421` | Да | Нет | Финансовые сведения. `CHECK (decision_day_offset <= 0)` |
| Генерация ключа в БД | `loans` | `loan_id` | `BIGSERIAL` | `5001` | Да | Да | Служебный ключ. PK |
| Связь с заёмщиком | `loans` | `borrower_id` | `BIGINT` | `1001` | Да | Нет | Служебный ключ. FK → `borrowers.borrower_id` |
| Тип продукта по договору | `loans` | `loan_type_id` | `SMALLINT` | `1` | Да | Нет | Открытые. FK → `loan_types.loan_type_id` |
| previous_application.AMT_CREDIT подтверждённого договора / учебная генерация / операционный ввод | `loans` | `principal_amount` | `NUMERIC(16,3)` | `180000.000` | Нет | Нет | Финансовые сведения. `CHECK (principal_amount > 0)` |
| Операционный ввод / учебная генерация | `loans` | `interest_rate` | `NUMERIC(5,2)` | `13.50` | Нет | Нет | Финансовые сведения. `CHECK (interest_rate BETWEEN 0 AND 100)` |
| Операционный ввод / учебная генерация | `loans` | `issue_date` | `DATE` | `2026-02-01` | Нет | Нет | Финансовые сведения |
| Операционный ввод / статус, подтверждённый историей | `loans` | `status` | `VARCHAR(20)` | `PENDING` | Да | Нет | Финансовые сведения. `CHECK (status IN ('PENDING', 'ACTIVE', 'CLOSED', 'DEFAULTED', 'UNKNOWN'))`. `DEFAULT 'PENDING'` |
| Операционный ввод / учебная генерация | `loans` | `outstanding_principal` | `NUMERIC(15,2)` | `103500.00` | Нет | Нет | Финансовые сведения. `CHECK (outstanding_principal >= 0)` |
| Метка происхождения | `loans` | `data_origin` | `VARCHAR(12)` | `home_credit` | Да | Нет | Открытые. `CHECK (data_origin IN ('home_credit', 'synthetic', 'operational'))`. `DEFAULT 'operational'` |
| Идентификатор договора | `loan_origins` | `loan_id` | `BIGINT` | `5001` | Да | Да | Служебный ключ. PK. FK → `loans.loan_id` |
| previous_application.SK_ID_PREV | `loan_origins` | `previous_application_id` | `BIGINT` | `1000001` | Да | Да | Служебный ключ. FK → `previous_applications.previous_application_id` |
| bureau.SK_ID_BUREAU | `bureau_loans` | `bureau_loan_id` | `BIGINT` | `5714464` | Да | Да | Служебный ключ. PK. `CHECK (bureau_loan_id > 0)` |
| bureau.SK_ID_CURR | `bureau_loans` | `application_id` | `BIGINT` | `100002` | Да | Нет | Служебный ключ. FK → `loan_applications.application_id` |
| bureau.CREDIT_TYPE | `bureau_loans` | `loan_type_id` | `SMALLINT` | `12` | Да | Нет | Открытые. FK → `loan_types.loan_type_id` |
| bureau.CREDIT_ACTIVE | `bureau_loans` | `credit_status` | `VARCHAR(24)` | `Active` | Да | Нет | Финансовые сведения. `CHECK (credit_status IN ('Active', 'Bad debt', 'Closed', 'Sold'))` |
| bureau.CREDIT_CURRENCY | `bureau_loans` | `currency_code` | `VARCHAR(20)` | `currency 1` | Да | Нет | Открытые. `CHECK (btrim(currency_code) <> '')` |
| bureau.DAYS_CREDIT | `bureau_loans` | `credit_day_offset` | `INTEGER` | `-497` | Да | Нет | Финансовые сведения. `CHECK (credit_day_offset <= 0)` |
| bureau.AMT_CREDIT_SUM | `bureau_loans` | `credit_amount` | `NUMERIC(16,3)` | `150000.000` | Нет | Нет | Финансовые сведения. `CHECK (credit_amount >= 0)` |
| bureau.AMT_CREDIT_SUM_DEBT | `bureau_loans` | `outstanding_amount` | `NUMERIC(16,3)` | `40000.000` | Нет | Нет | Финансовые сведения |
| bureau.AMT_CREDIT_SUM_OVERDUE | `bureau_loans` | `overdue_amount` | `NUMERIC(16,3)` | `0.000` | Да | Нет | Финансовые сведения. `CHECK (overdue_amount >= 0)` |
| bureau_balance.SK_ID_BUREAU | `bureau_monthly_statuses` | `bureau_loan_id` | `BIGINT` | `5714464` | Да | Нет | Служебный ключ. часть PK `(bureau_loan_id, month_offset)`. FK → `bureau_loans.bureau_loan_id` |
| bureau_balance.MONTHS_BALANCE | `bureau_monthly_statuses` | `month_offset` | `SMALLINT` | `-3` | Да | Нет | Финансовые сведения. часть PK `(bureau_loan_id, month_offset)`. `CHECK (month_offset <= 0)` |
| bureau_balance.STATUS | `bureau_monthly_statuses` | `status_code` | `CHAR(1)` | `C` | Да | Нет | Финансовые сведения. `CHECK (status_code IN ('0', '1', '2', '3', '4', '5', 'C', 'X'))` |
| POS_CASH_balance.SK_ID_PREV через loan_origins | `pos_cash_monthly_balances` | `loan_id` | `BIGINT` | `5001` | Да | Нет | Служебный ключ. часть PK `(loan_id, month_offset)`. FK → `loans.loan_id` |
| POS_CASH_balance.MONTHS_BALANCE | `pos_cash_monthly_balances` | `month_offset` | `SMALLINT` | `-8` | Да | Нет | Финансовые сведения. часть PK `(loan_id, month_offset)`. `CHECK (month_offset <= 0)` |
| POS_CASH_balance.NAME_CONTRACT_STATUS | `pos_cash_monthly_balances` | `contract_status` | `VARCHAR(24)` | `Active` | Да | Нет | Финансовые сведения. `CHECK (btrim(contract_status) <> '')` |
| POS_CASH_balance.CNT_INSTALMENT_FUTURE | `pos_cash_monthly_balances` | `remaining_installments` | `SMALLINT` | `6` | Нет | Нет | Финансовые сведения. `CHECK (remaining_installments >= 0)` |
| POS_CASH_balance.SK_DPD | `pos_cash_monthly_balances` | `days_past_due` | `INTEGER` | `12` | Да | Нет | Финансовые сведения. `CHECK (days_past_due >= 0)` |
| credit_card_balance.SK_ID_PREV через loan_origins | `card_monthly_balances` | `loan_id` | `BIGINT` | `5002` | Да | Нет | Служебный ключ. часть PK `(loan_id, month_offset)`. FK → `loans.loan_id` |
| credit_card_balance.MONTHS_BALANCE | `card_monthly_balances` | `month_offset` | `SMALLINT` | `-1` | Да | Нет | Финансовые сведения. часть PK `(loan_id, month_offset)`. `CHECK (month_offset <= 0)` |
| credit_card_balance.AMT_BALANCE | `card_monthly_balances` | `balance_amount` | `NUMERIC(16,3)` | `14600.000` | Да | Нет | Финансовые сведения |
| credit_card_balance.AMT_CREDIT_LIMIT_ACTUAL | `card_monthly_balances` | `credit_limit` | `NUMERIC(16,3)` | `50000.000` | Да | Нет | Финансовые сведения. `CHECK (credit_limit >= 0)` |
| credit_card_balance.SK_DPD | `card_monthly_balances` | `days_past_due` | `INTEGER` | `0` | Да | Нет | Финансовые сведения. `CHECK (days_past_due >= 0)` |
| Генерация ключа в БД | `loan_installments` | `installment_id` | `BIGSERIAL` | `90001` | Да | Да | Служебный ключ. PK |
| installments_payments.SK_ID_PREV через loan_origins | `loan_installments` | `loan_id` | `BIGINT` | `5001` | Да | Нет | Служебный ключ. FK → `loans.loan_id`. часть UNIQUE `(loan_id, installment_version, installment_number)` |
| installments_payments.NUM_INSTALMENT_VERSION | `loan_installments` | `installment_version` | `SMALLINT` | `1` | Да | Нет | Финансовые сведения. часть UNIQUE `(loan_id, installment_version, installment_number)`. `CHECK (installment_version >= 0)` |
| installments_payments.NUM_INSTALMENT_NUMBER | `loan_installments` | `installment_number` | `SMALLINT` | `2` | Да | Нет | Финансовые сведения. часть UNIQUE `(loan_id, installment_version, installment_number)`. `CHECK (installment_number > 0)` |
| installments_payments.DAYS_INSTALMENT | `loan_installments` | `due_day_offset` | `INTEGER` | `-30` | Да | Нет | Финансовые сведения |
| installments_payments.AMT_INSTALMENT | `loan_installments` | `scheduled_amount` | `NUMERIC(16,3)` | `10000.000` | Да | Нет | Финансовые сведения. `CHECK (scheduled_amount >= 0)` |
| Генерация ключа в БД | `payments` | `payment_id` | `BIGSERIAL` | `170001` | Да | Да | Служебный ключ. PK |
| Связь по исходному ключу взноса | `payments` | `installment_id` | `BIGINT` | `90001` | Да | Нет | Служебный ключ. FK → `loan_installments.installment_id` |
| installments_payments.DAYS_ENTRY_PAYMENT | `payments` | `paid_day_offset` | `INTEGER` | `-28` | Да | Нет | Финансовые сведения |
| installments_payments.AMT_PAYMENT | `payments` | `paid_amount` | `NUMERIC(16,3)` | `6000.000` | Да | Нет | Финансовые сведения. `CHECK (paid_amount >= 0)` |
| Номер файла Parquet (0 или 1) | `payments` | `source_part` | `SMALLINT` | `0` | Да | Нет | Служебный ключ. часть UNIQUE `(source_part, source_row_number)`. `CHECK (source_part IN (0, 1))` |
| Номер строки в исходном файле, с 1 | `payments` | `source_row_number` | `BIGINT` | `174001` | Да | Нет | Служебный ключ. часть UNIQUE `(source_part, source_row_number)`. `CHECK (source_row_number > 0)` |
| Генерация ключа в БД | `collaterals` | `collateral_id` | `BIGSERIAL` | `901` | Да | Да | Служебный ключ. PK |
| Учебная связь с договором | `collaterals` | `loan_id` | `BIGINT` | `5003` | Да | Нет | Служебный ключ. FK → `loans.loan_id` |
| Учебная генерация | `collaterals` | `collateral_type` | `VARCHAR(40)` | `vehicle` | Да | Нет | Открытые. `CHECK (btrim(collateral_type) <> '')` |
| Учебная генерация | `collaterals` | `appraised_value` | `NUMERIC(15,2)` | `120000.00` | Да | Нет | Финансовые сведения. `CHECK (appraised_value >= 0)` |
| Учебная генерация | `collaterals` | `appraisal_date` | `DATE` | `2026-02-01` | Да | Нет | Финансовые сведения |
| Учебная генерация | `collaterals` | `data_origin` | `VARCHAR(12)` | `synthetic` | Да | Нет | Открытые. `CHECK (data_origin IN ('home_credit', 'synthetic', 'operational'))`. `DEFAULT 'synthetic'` |
| Генерация ключа в БД | `guarantors` | `guarantor_id` | `BIGSERIAL` | `7001` | Да | Да | Служебный ключ. PK |
| Учебная генерация | `guarantors` | `full_name` | `VARCHAR(255)` | `Учебный поручитель 001` | Да | Нет | ПДн. `CHECK (btrim(full_name) <> '')` |
| Операционный ввод, для учебного примера NULL | `guarantors` | `tax_id` | `VARCHAR(12)` | `NULL` | Нет | Да | ПДн. UNIQUE для заполненных значений, NULL может повторяться. `CHECK (tax_id ~ '^[0-9]{12}$')` |
| Учебная генерация | `guarantors` | `data_origin` | `VARCHAR(12)` | `synthetic` | Да | Нет | Открытые. `CHECK (data_origin IN ('home_credit', 'synthetic', 'operational'))`. `DEFAULT 'synthetic'` |
| Учебная связь с договором | `loan_guarantors` | `loan_id` | `BIGINT` | `5003` | Да | Нет | Служебный ключ. часть PK `(loan_id, guarantor_id)`. FK → `loans.loan_id` |
| Учебная связь с поручителем | `loan_guarantors` | `guarantor_id` | `BIGINT` | `7001` | Да | Нет | Служебный ключ. часть PK `(loan_id, guarantor_id)`. FK → `guarantors.guarantor_id` |
| Учебная генерация | `loan_guarantors` | `guarantee_amount` | `NUMERIC(15,2)` | `65000.00` | Да | Нет | Финансовые сведения. `CHECK (guarantee_amount > 0)` |
| Генерация ключа в БД | `financial_reports` | `report_id` | `BIGSERIAL` | `801` | Да | Да | Служебный ключ. PK |
| Учебная связь с заёмщиком | `financial_reports` | `borrower_id` | `BIGINT` | `1001` | Да | Нет | Служебный ключ. FK → `borrowers.borrower_id`. часть UNIQUE `(borrower_id, report_year)` |
| Учебная генерация | `financial_reports` | `report_year` | `SMALLINT` | `2025` | Да | Нет | Финансовые сведения. часть UNIQUE `(borrower_id, report_year)`. `CHECK (report_year BETWEEN 1900 AND 9999)` |
| Учебная генерация | `financial_reports` | `revenue` | `NUMERIC(15,2)` | `800000.00` | Да | Нет | Финансовые сведения. `CHECK (revenue >= 0)` |
| Учебная генерация | `financial_reports` | `net_profit` | `NUMERIC(15,2)` | `-12000.00` | Да | Нет | Финансовые сведения |
| Учебная генерация | `financial_reports` | `data_origin` | `VARCHAR(12)` | `synthetic` | Да | Нет | Открытые. `CHECK (data_origin IN ('home_credit', 'synthetic', 'operational'))`. `DEFAULT 'synthetic'` |
| Генерация ключа в БД | `audit_log` | `audit_id` | `BIGSERIAL` | `10001` | Да | Да | Закрытый аудит. PK |
| sql/triggers_functions.sql | `audit_log` | `changed_at` | `TIMESTAMPTZ` | `2026-12-03 15:10:00+03` | Да | Нет | Закрытый аудит. `DEFAULT NOW()` |
| sql/triggers_functions.sql | `audit_log` | `changed_by` | `TEXT` | `credit_operator` | Да | Нет | Закрытый аудит. `DEFAULT CURRENT_USER` |
| Триггер аудита, TG_TABLE_NAME | `audit_log` | `table_name` | `TEXT` | `loans` | Да | Нет | Закрытый аудит |
| Триггер аудита, TG_OP | `audit_log` | `operation` | `VARCHAR(10)` | `UPDATE` | Да | Нет | Закрытый аудит. `CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE'))` |
| to_jsonb(OLD) в триггере | `audit_log` | `old_data` | `JSONB` | `{"status":"PENDING"}` | Нет | Нет | Закрытый аудит |
| to_jsonb(NEW) в триггере | `audit_log` | `new_data` | `JSONB` | `{"status":"ACTIVE"}` | Нет | Нет | Закрытый аудит |

## 5. Классификация данных

### 5.1. Персональные данные (152-ФЗ)

В рабочей базе ФИО и ИНН относятся к ПДн. Возраст на момент заявки, тип и сумма дохода могут относиться к ПДн при привязке к человеку. Для связующих ключей и связанных строк применяем те же ограничения, если они позволяют восстановить профиль заявителя. Учебные примеры и ID из публичного источника обрабатываем с учётом этого разделения. [Статья 3 152-ФЗ](https://mintrud.gov.ru/docs/laws/130)

| Таблица | Поля |
| :--- | :--- |
| `borrowers` | `full_name`, `tax_id` |
| `loan_applications` | `birth_day_offset`, `income_type`, `declared_income` |
| `guarantors` | `full_name`, `tax_id` |

### 5.2. Коммерческая тайна и закрытые данные (98-ФЗ и 149-ФЗ)

В проекте суммы договоров, ставки, остатки, статусы риска, платежи, оценки залогов и финансовую отчётность считаем данными ограниченного доступа. В реальной организации коммерческая тайна требует введённого обладателем режима. Для аудита нужен отдельный доступ администратора: `old_data` и `new_data` могут содержать значения из закрытых полей. [98-ФЗ](https://rospatent.gov.ru/ru/documents/fed-zakon-98-29072004/download#page=1) · [149-ФЗ, статья 9](https://www.mos.ru/upload/content/files/49f9413d933d184672cf64f8b9b94f1e/2Federalniizakonot27_07_2006N149-FZ%28red_ot12_12_2023.pdf#page=9)

| Таблица | Поля |
| :--- | :--- |
| `loan_applications` | `credit_amount`, `annuity_amount`, `target` |
| `previous_applications` | `requested_amount`, `credit_amount`, `application_status`, `decision_day_offset` |
| `loans` | `principal_amount`, `interest_rate`, `issue_date`, `status`, `outstanding_principal` |
| `bureau_loans` | `credit_status`, `credit_day_offset`, `credit_amount`, `outstanding_amount`, `overdue_amount` |
| `bureau_monthly_statuses` | `month_offset`, `status_code` |
| `pos_cash_monthly_balances` | `month_offset`, `contract_status`, `remaining_installments`, `days_past_due` |
| `card_monthly_balances` | `month_offset`, `balance_amount`, `credit_limit`, `days_past_due` |
| `loan_installments` | `installment_version`, `installment_number`, `due_day_offset`, `scheduled_amount` |
| `payments` | `paid_day_offset`, `paid_amount` |
| `collaterals` | `appraised_value`, `appraisal_date` |
| `loan_guarantors` | `guarantee_amount` |
| `financial_reports` | `report_year`, `revenue`, `net_profit` |
| `audit_log` | `audit_id`, `changed_at`, `changed_by`, `table_name`, `operation`, `old_data`, `new_data` |

### 5.3. Открытые данные

Как открытые используем отдельные справочники типов кредитов и кодов валют, признаки происхождения и деления источника. Эти значения можно показывать в агрегатах. Технические ключи в строках заявок, платежей и договоров отдельно не выгружаем. Публичный CSV формируем из разрешённой витрины без прямых идентификаторов и строк аудита.

| Таблица | Поля |
| :--- | :--- |
| `loan_types` | `loan_type_id`, `source_system`, `type_name` |
| `loan_applications` | `loan_type_id`, `source_split` |
| `previous_applications` | `loan_type_id` |
| `loans` | `loan_type_id`, `data_origin` |
| `bureau_loans` | `loan_type_id`, `currency_code` |
| `collaterals` | `collateral_type`, `data_origin` |
| `guarantors` | `data_origin` |
| `financial_reports` | `data_origin` |
