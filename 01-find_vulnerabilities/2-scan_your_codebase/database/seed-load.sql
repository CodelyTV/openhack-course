insert into users (id, name, email)
select 'user-' || substr(md5('load-user-' || g), 1, 8),
	(array['Lucía', 'Hugo', 'Martina', 'Mateo', 'Sofía', 'Leo', 'Valeria', 'Daniel', 'Paula', 'Álvaro', 'Julia', 'Marcos', 'Carla', 'Adrián', 'Noa', 'Diego'])[1 + (g % 16)]
		|| ' ' ||
		(array['García', 'Martínez', 'López', 'Sánchez', 'Pérez', 'Gómez', 'Fernández', 'Ruiz', 'Díaz', 'Moreno', 'Álvarez', 'Romero', 'Navarro', 'Torres'])[1 + ((g / 16) % 14)],
	'customer' || g || '@example.com'
from generate_series(1, 500) g
on conflict do nothing;

insert into products (id, name, collection, category, description, price_amount, price_currency, badges, accent)
select 'load-product-' || g,
	(array['Monolith', 'Microservice', 'Saga', 'Projection', 'Repository', 'Adapter', 'Port', 'Specification', 'Middleware', 'Pipeline', 'Lambda', 'Cache'])[1 + (g % 12)]
		|| ' ' ||
		(array['Tee', 'Hoodie', 'Overshirt', 'Chinos', 'Jacket', 'Knit', 'Shirt', 'Vest'])[1 + ((g / 12) % 8)]
		|| ' ' || g,
	(array['Architecture Drop', 'Core Wardrobe', 'Signal Series'])[1 + (g % 3)],
	(array['T-shirts', 'Sweatshirts', 'Overshirts', 'Trousers', 'Outerwear', 'Sweatshirts', 'Shirts', 'Outerwear'])[1 + ((g / 12) % 8)],
	'Load testing garment number ' || g || '. Built to survive heavy traffic and still look sharp after every deploy.',
	29 + (g * 7) % 120,
	'EUR',
	case g % 4 when 0 then array['New'] when 1 then array['Low stock'] when 2 then array['Limited edition'] else array[]::text[] end,
	(array['green', 'violet', 'yellow', 'pink'])[1 + (g % 4)]
from generate_series(1, 120) g
on conflict do nothing;

insert into product_variants (id, product_id, color, color_hex, size, online_stock, chest, length)
select p.id || '-' || lower(c.name) || '-' || lower(s.size),
	p.id,
	c.name,
	c.hex,
	s.size,
	(hashtext(p.id || c.name || s.size) & 31) % 25,
	s.chest,
	s.length
from products p
cross join (values ('Black', '#1a1a1a'), ('White', '#f4f3ee'), ('Navy', '#26364f'), ('Sand', '#cbb693')) as c(name, hex)
cross join (values ('XS', 92, 66), ('S', 96, 68), ('M', 100, 70), ('L', 104, 72), ('XL', 108, 74)) as s(size, chest, length)
where p.id like 'load-product-%'
on conflict do nothing;

insert into checkouts (id, delivery_method, status)
select 'checkout-' || u.id,
	(array['home-delivery', 'store-pickup'])[1 + (abs(hashtext(u.id)) % 2)],
	'draft'
from users u
on conflict do nothing;

with variants_numbered as (
	select v.id as variant_id, v.product_id,
		row_number() over (order by v.id) as rn, count(*) over () as total
	from product_variants v
),
checkouts_numbered as (
	select c.id as checkout_id, abs(hashtext(c.id)) as seed
	from checkouts c
)
insert into checkout_lines (checkout_id, product_id, variant_id, quantity)
select c.checkout_id, vn.product_id, vn.variant_id, 1 + ((c.seed + slot) % 3)
from checkouts_numbered c
cross join generate_series(0, 4) slot
join variants_numbered vn on vn.rn = ((c.seed + slot * 7919) % vn.total) + 1
where slot < 1 + (c.seed % 5)
on conflict do nothing;

with users_numbered as (
	select id, row_number() over (order by id) as rn, count(*) over () as total
	from users
)
insert into orders (id, user_id, delivery_method, subtotal_amount, currency, status, created_at)
select 'order-' || substr(md5('load-order-' || g), 1, 12),
	un.id,
	(array['home-delivery', 'store-pickup'])[1 + (g % 2)],
	0,
	'EUR',
	'confirmed',
	now() - ((g % 730) || ' days')::interval - ((g % 24) || ' hours')::interval - ((g % 60) || ' minutes')::interval
from generate_series(1, 10000) g
join users_numbered un on un.rn = (abs(hashtext('load-order-user-' || g)) % un.total) + 1
on conflict do nothing;

with variants_numbered as (
	select v.id as variant_id, v.product_id, p.price_amount,
		row_number() over (order by v.id) as rn, count(*) over () as total
	from product_variants v
	join products p on p.id = v.product_id
),
load_orders as (
	select id as order_id, abs(hashtext(id)) as seed
	from orders
	where not exists (select 1 from order_lines ol where ol.order_id = orders.id)
)
insert into order_lines (order_id, product_id, variant_id, quantity, unit_price_amount)
select o.order_id, vn.product_id, vn.variant_id, 1 + ((o.seed + slot) % 3), vn.price_amount
from load_orders o
cross join generate_series(0, 4) slot
join variants_numbered vn on vn.rn = ((o.seed + slot * 104729) % vn.total) + 1
where slot < 1 + (o.seed % 5)
on conflict do nothing;

update orders o
set subtotal_amount = coalesce((select sum(ol.quantity * ol.unit_price_amount) from order_lines ol where ol.order_id = o.id), 0)
where o.subtotal_amount = 0;

with purchases as (
	select o.user_id, ol.product_id, min(o.created_at) as purchased_at
	from orders o
	join order_lines ol on ol.order_id = o.id
	group by o.user_id, ol.product_id
),
numbered as (
	select user_id, product_id, purchased_at, abs(hashtext(user_id || product_id || 'load')) as seed
	from purchases
)
insert into product_reviews (id, product_id, user_id, rating, comment, image_media_type, image_data, status, created_at)
select 'review-' || substr(md5('load-review-' || user_id || product_id), 1, 12),
	product_id,
	user_id,
	1 + (seed % 5),
	(array[
		'Great fit and the fabric feels premium.',
		'Runs a bit large, size down if you are between sizes.',
		'My new favourite piece. Wearing it every week.',
		'Nice design, but the colour is darker than in the photos.',
		null,
		'Super comfortable and survived the washing machine perfectly.',
		'Expected better stitching for the price.',
		'Got compliments the first day I wore it.',
		'BUY CHEAP FOLLOWERS NOW at totally-legit-store.example',
		'Shipping was fast and the packaging was lovely.'
	])[1 + (seed % 10)],
	case when seed % 7 = 0 then 'image/png' end,
	case when seed % 7 = 0 then decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64') end,
	case
		when seed % 10 = 8 then 'spam'
		when seed % 10 = 4 then 'pending-validation'
		else 'published'
	end,
	purchased_at + ((1 + seed % 20) || ' days')::interval
from numbered
where seed % 3 <> 0
on conflict do nothing;
