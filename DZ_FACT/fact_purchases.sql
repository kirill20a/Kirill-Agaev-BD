--(PostgreSQL): таблица фактов

do $$
declare
    var_table text;
begin

    -- Проверка наличия таблиц ресурсов 
    foreach var_table in array array['dim_products', 'dim_ranges', 'dim_product_groups', 'dim_vendors']
    loop
        if to_regclass('public.' || var_table) is null then
            raise exception 'Не найдена таблица ресурса: %', var_table;
        end if;
    end loop;


    -- Повторный запуск: существующую таблицу и данные не трогаем
    if to_regclass('public.fact_purchases') is not null then
        raise notice 'Таблица fact_purchases уже существует, создание пропущено';
        return;
    end if;


    -- Создание таблицы фактов
    begin

        create sequence seq_fact_purchases;
        comment on sequence seq_fact_purchases is 'Счётчик кодов фактов закупки';

        create table fact_purchases
        (
            id bigint default nextval('public.seq_fact_purchases') not null,
            product_id bigint not null,
            range_id bigint not null,
            product_group_id bigint not null,
            vendor_id bigint not null,
            quantity numeric(18,4) not null,
            amount numeric(18,2) not null,
            date_add timestamp not null default now(),
            time_id bigint not null
        );

        -- Счётчик удаляется вместе с таблицей
        alter sequence seq_fact_purchases owned by fact_purchases.id;

        comment on table fact_purchases is 'Факт: закупка продукции';
        comment on column fact_purchases.id is 'Уникальный код';
        comment on column fact_purchases.product_id is 'Код номенклатуры';
        comment on column fact_purchases.range_id is 'Код единицы измерения';
        comment on column fact_purchases.product_group_id is 'Код группы номенклатуры';
        comment on column fact_purchases.vendor_id is 'Код поставщика';
        comment on column fact_purchases.quantity is 'Количество';
        comment on column fact_purchases.amount is 'Сумма';
        comment on column fact_purchases.date_add is 'Дата вставки';
        comment on column fact_purchases.time_id is 'Код временного отрезка';

        exception when others then
            raise notice 'Ошибка при создании таблицы fact_purchases: %', sqlerrm;
            raise;
    end;


    -- Первичный ключ и связи с таблицами ресурсов
    begin

        alter table fact_purchases add constraint pk_fact_purchases primary key (id);
        comment on constraint pk_fact_purchases on fact_purchases is 'Первичный ключ факта закупки';

        alter table fact_purchases add constraint fk_fact_purchases_product
            foreign key (product_id) references public.dim_products (id);
        comment on constraint fk_fact_purchases_product on fact_purchases is 'Связь с ресурсом номенклатуры';

        alter table fact_purchases add constraint fk_fact_purchases_range
            foreign key (range_id) references public.dim_ranges (id);
        comment on constraint fk_fact_purchases_range on fact_purchases is 'Связь с ресурсом единиц измерения';

        alter table fact_purchases add constraint fk_fact_purchases_product_group
            foreign key (product_group_id) references public.dim_product_groups (id);
        comment on constraint fk_fact_purchases_product_group on fact_purchases is 'Связь с ресурсом групп номенклатуры';

        alter table fact_purchases add constraint fk_fact_purchases_vendor
            foreign key (vendor_id) references public.dim_vendors (id);
        comment on constraint fk_fact_purchases_vendor on fact_purchases is 'Связь с ресурсом поставщиков';

        -- Таблица временных отрезков может появиться позже
        if to_regclass('public.dim_time') is not null then
            alter table fact_purchases add constraint fk_fact_purchases_time
                foreign key (time_id) references public.dim_time (id);
            comment on constraint fk_fact_purchases_time on fact_purchases is 'Связь с ресурсом временных отрезков';
        else
            raise notice 'Таблица dim_time не найдена: связь с временным отрезком не создана';
        end if;

        exception when others then
            raise notice 'Ошибка при создании ключей и связей fact_purchases: %', sqlerrm;
            raise;
    end;


    -- Индексы по ключам для выборок и анализа
    begin

        create index idx_fact_purchases_product_id on fact_purchases (product_id);
        create index idx_fact_purchases_range_id on fact_purchases (range_id);
        create index idx_fact_purchases_product_group_id on fact_purchases (product_group_id);
        create index idx_fact_purchases_vendor_id on fact_purchases (vendor_id);
        create index idx_fact_purchases_time_id on fact_purchases (time_id);

        exception when others then
            raise notice 'Ошибка при создании индексов fact_purchases: %', sqlerrm;
            raise;
    end;

    raise notice 'Таблица fact_purchases создана';

end $$;