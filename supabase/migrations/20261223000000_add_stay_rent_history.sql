-- Rent terms a stay had before each room transfer, oldest first, so that moving a guest
-- does not re-price the days already spent in the old room. Each entry:
--   {"until": "<clock time>", "room_id": "...", "rate": 8000, "rental_type": "monthly",
--    "minimum_days": 15, "minimum_charge": 4000}
-- Existing stays keep an empty list and are billed exactly as before.
-- Apply this BEFORE releasing the app version that writes the column.
alter table public.stays
  add column if not exists rent_history jsonb not null default '[]'::jsonb;

comment on column public.stays.rent_history is
  'Rent terms before each room transfer, oldest first. Written by the app.';

-- Let the API see the new column straight away.
notify pgrst, 'reload schema';
