-- Move pg_net out of the public schema (advisor: extension_in_public).
-- Kept separate so a failure here can't block the other hardening fixes.
-- The trigger calls net.http_post(...) by name at run time, and the "net"
-- schema is recreated by the extension, so nothing else needs changing.
drop extension if exists pg_net;
create extension pg_net with schema extensions;
