-- State for customer addresses (auto-filled from the pincode in the app).
-- Order address snapshots pick it up automatically via to_jsonb(address).
alter table public.addresses add column if not exists state text;
