do $$
begin

      
    -- 0. Очистка для повторного запуска
      
    begin
        drop table if exists fact_personnel cascade;
        drop table if exists fact_sales cascade;
        drop sequence if exists seq_fact_personnel cascade;
        drop sequence if exists seq_fact_sales cascade;
    exception when others then
        raise notice 'Ошибка при очистке: %', SQLERRM;
        raise;
    end;


      
    -- 1. Таблица фактов продаж
      
    begin

        create sequence seq_fact_sales;
        comment on sequence seq_fact_sales is 'Счётчик внутренних кодов фактов продаж';

        create table fact_sales
        (
            id bigint default nextval('public.seq_fact_sales') not null,
            storage_id bigint not null,
            product_id bigint not null,
            product_group_id bigint not null,
            measurement_unit_id bigint not null,
            employee_id bigint not null,
            quantity numeric(18,4) not null,
            amount numeric(18,2) not null,
            time_id bigint not null,

            constraint ck_fact_sales_quantity check (quantity <> 0),
            constraint ck_fact_sales_amount check (amount <> 0)
        );
        alter sequence seq_fact_sales owned by fact_sales.id;

        comment on table fact_sales is 'Факт: помесячные продажи по ресурсам OLAP';
        comment on column fact_sales.id is 'Код факта продажи';
        comment on column fact_sales.storage_id is 'Код склада продажи (ресурс dim_storages)';
        comment on column fact_sales.product_id is 'Код проданного продукта (ресурс dim_products)';
        comment on column fact_sales.product_group_id is 'Код категории продукта (ресурс dim_product_groups)';
        comment on column fact_sales.measurement_unit_id is 'Код базовой единицы измерения (ресурс dim_measurement_units)';
        comment on column fact_sales.employee_id is 'Код сотрудника (ресурс dim_employees)';
        comment on column fact_sales.quantity is 'Количество продукта в базовой единице измерения; отрицательное при возврате';
        comment on column fact_sales.amount is 'Сумма строки чека; отрицательная при возврате';
        comment on column fact_sales.time_id is 'Код месяца продажи (ресурс dim_time)';

    exception when others then
        raise notice 'Ошибка при создании таблицы фактов продаж: %', SQLERRM;
        raise;
    end;


      
    -- 2. Ключи и связи фактов продаж
      
    begin

        alter table fact_sales add constraint pk_fact_sales primary key (id);
        comment on constraint pk_fact_sales on fact_sales is 'Первичный ключ факта продажи';

        alter table fact_sales add constraint fk_fact_sales_storage
            foreign key (storage_id) references dim_storages (id);
        comment on constraint fk_fact_sales_storage on fact_sales is 'Связь факта продажи со складом';

        alter table fact_sales add constraint fk_fact_sales_product
            foreign key (product_id) references dim_products (id);
        comment on constraint fk_fact_sales_product on fact_sales is 'Связь факта продажи с продуктом';

        alter table fact_sales add constraint fk_fact_sales_product_group
            foreign key (product_group_id) references dim_product_groups (id);
        comment on constraint fk_fact_sales_product_group on fact_sales is 'Связь факта продажи с категорией продукта';

        alter table fact_sales add constraint fk_fact_sales_measurement_unit
            foreign key (measurement_unit_id) references dim_measurement_units (id);
        comment on constraint fk_fact_sales_measurement_unit on fact_sales is 'Связь факта продажи с базовой единицей измерения';

        alter table fact_sales add constraint fk_fact_sales_employee
            foreign key (employee_id) references dim_employees (id);
        comment on constraint fk_fact_sales_employee on fact_sales is 'Связь факта продажи с сотрудником';

        alter table fact_sales add constraint fk_fact_sales_time
            foreign key (time_id) references dim_time (id);
        comment on constraint fk_fact_sales_time on fact_sales is 'Связь факта продажи с месяцем операции';

        -- Индексы для OLAP-запросов
        create index ix_fact_sales_time on fact_sales (time_id);
        create index ix_fact_sales_storage on fact_sales (storage_id);
        create index ix_fact_sales_product on fact_sales (product_id);
        create index ix_fact_sales_employee on fact_sales (employee_id);

    exception when others then
        raise notice 'Ошибка при создании ключей и связей фактов продаж: %', SQLERRM;
        raise;
    end;


      
    -- 3. «рабочие смены» (dim_shifts)
    --    Нужен, чтобы идентифицировать смену в факте персонала
      
    begin

        create sequence seq_dim_shifts;
        comment on sequence seq_dim_shifts is 'Счётчик кодов ресурса «рабочие смены»';

        create table dim_shifts
        (
            id bigint default nextval('public.seq_dim_shifts') not null,
            shift_code varchar(32) not null,
            shift_name varchar(128) not null,
            shift_type varchar(16) not null,
            planned_hours numeric(6,2) not null,

            constraint pk_dim_shifts primary key (id),
            constraint uq_dim_shifts_code unique (shift_code),
            constraint ck_dim_shifts_type check (shift_type in ('day', 'night', 'mixed')),
            constraint ck_dim_shifts_hours check (planned_hours > 0)
        );
        alter sequence seq_dim_shifts owned by dim_shifts.id;

        comment on table dim_shifts is 'Ресурс: типы рабочих смен';
        comment on column dim_shifts.id is 'Код смены';
        comment on column dim_shifts.shift_code is 'Символьный код смены';
        comment on column dim_shifts.shift_name is 'Наименование смены';
        comment on column dim_shifts.shift_type is 'Тип смены: day / night / mixed';
        comment on column dim_shifts.planned_hours is 'Плановая продолжительность смены, ч';

    exception when others then
        raise notice 'Ошибка при создании ресурса «рабочие смены»: %', SQLERRM;
        raise;
    end;


      
    -- 4. Таблица фактов персонала
      
    begin

        create sequence seq_fact_personnel;
        comment on sequence seq_fact_personnel is 'Счётчик внутренних кодов фактов работы персонала';

        create table fact_personnel
        (
            id bigint default nextval('public.seq_fact_personnel') not null,
            employee_id bigint not null,
            shift_id bigint not null,
            working_hours numeric(10,2) not null,
            time_id bigint not null,

            constraint ck_fact_personnel_hours check (working_hours >= 0)
        );
        alter sequence seq_fact_personnel owned by fact_personnel.id;

        comment on table fact_personnel is 'Факт: закрытые смены и отработанные часы сотрудника (строка на смену)';
        comment on column fact_personnel.id is 'Код факта работы персонала';
        comment on column fact_personnel.employee_id is 'Код сотрудника (ресурс dim_employees)';
        comment on column fact_personnel.shift_id is 'Код смены (ресурс dim_shifts)';
        comment on column fact_personnel.working_hours is 'Фактическая продолжительность смены в часах с учётом ручной корректировки';
        comment on column fact_personnel.time_id is 'Код месяца начала смены (ресурс dim_time)';

    exception when others then
        raise notice 'Ошибка при создании таблицы фактов персонала: %', SQLERRM;
        raise;
    end;


      
    -- 5. Ключи и связи фактов персонала
      
    begin

        alter table fact_personnel add constraint pk_fact_personnel primary key (id);
        comment on constraint pk_fact_personnel on fact_personnel is 'Первичный ключ факта работы персонала';

        alter table fact_personnel add constraint fk_fact_personnel_employee
            foreign key (employee_id) references dim_employees (id);
        comment on constraint fk_fact_personnel_employee on fact_personnel is 'Связь факта работы персонала с сотрудником';

        alter table fact_personnel add constraint fk_fact_personnel_shift
            foreign key (shift_id) references dim_shifts (id);
        comment on constraint fk_fact_personnel_shift on fact_personnel is 'Связь факта работы персонала со сменой';

        alter table fact_personnel add constraint fk_fact_personnel_time
            foreign key (time_id) references dim_time (id);
        comment on constraint fk_fact_personnel_time on fact_personnel is 'Связь факта работы персонала с месяцем начала смены';

        -- Индексы для OLAP-запросов
        create index ix_fact_personnel_time on fact_personnel (time_id);
        create index ix_fact_personnel_employee on fact_personnel (employee_id);
        create index ix_fact_personnel_shift on fact_personnel (shift_id);

    exception when others then
        raise notice 'Ошибка при создании ключей и ограничений фактов персонала: %', SQLERRM;
        raise;
    end;

end $$;