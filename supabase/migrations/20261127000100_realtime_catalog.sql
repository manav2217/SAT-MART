-- Send catalog and settings changes over Realtime so the customer app updates
-- live when the owner edits items/categories/settings or the sync runs.
-- (Row level security still applies: customers only receive rows they can read.)
alter publication supabase_realtime add table public.items, public.categories, public.store_settings;
