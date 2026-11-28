# 1. Overview

## 1.1 The business

- **Store:** SAT MART, a unit of Shree Ashapura Traders.
- **Type:** kirana (groceries), cosmetics and general store.
- **Existing software:** the shop bills customers in **Turnover Center** (also called TOC, built on Figgro ERP). It runs on a Windows PC in the shop with a Microsoft SQL Server database.

## 1.2 Goal

Let customers order from the shop on their phone, for home delivery or store pickup, paying online or on delivery. Products, prices and stock should come from Turnover Center so staff do not enter them twice.

## 1.3 Who uses what

| User | Uses | Main tasks |
|---|---|---|
| Customer | Mobile app (Android, iOS) | Browse, search, add to cart, order, pay, track order, reorder |
| Owner / staff | Web dashboard | Accept and move orders, edit item photos and details, categories, store settings, see sync status |
| Shop PC | Sync agent (planned) | Copy items, prices and stock from Turnover Center every few minutes |

There is **no customer website**. Customers use only the mobile app.

## 1.4 Main parts

| Part | Technology | Where it runs |
|---|---|---|
| Customer app | Flutter (Dart) | Customer's Android/iOS phone |
| Owner dashboard | Flutter Web (Dart) | Browser; hosted on Cloudflare Pages |
| Shared package `sat_core` | Dart | Used by both apps |
| Database, login, file storage | Supabase (PostgreSQL) | Supabase cloud |
| Server functions | Supabase Edge Functions (TypeScript/Deno) | Supabase cloud |
| Online payments | Razorpay | Razorpay cloud |
| Push notifications | Firebase Cloud Messaging (FCM) | Google cloud |
| Sync agent | Python 3 | Shop PC (Windows) |

## 1.5 Rules of ownership (which system owns which data)

| Data | Owned by | Notes |
|---|---|---|
| Item name, price, MRP, stock, GST | Turnover Center | Read-only in the dashboard for synced items |
| Item photo, description, category, "Best offers", hidden/visible | Dashboard | Kept when the sync updates prices |
| Categories, store settings | Dashboard | |
| Orders, payments | App + backend | Prices are always re-checked on the server |
| Billing (invoice) | Turnover Center | Staff still bill the order in TOC when packing it |

## 1.6 Order rules

- **Fulfilment:** home delivery or store pickup (each can be turned off in settings).
- **Payment:** online (Razorpay: UPI, cards, netbanking) or cash/UPI on delivery / pay at store (each can be turned off).
- **Delivery fee:** fixed fee, free above a set amount. Both set in the dashboard.
- **Minimum order amount:** set in the dashboard.
- **Delivery area:** list of allowed pincodes. Empty list means deliver anywhere.
- **Customer cancel:** allowed only while the order is "placed" or "awaiting payment" and not paid.

## 1.7 Order statuses

| Status | Meaning |
|---|---|
| `pending_payment` | Online order created, payment not finished yet |
| `placed` | New order, waiting for the store |
| `confirmed` | Store accepted it |
| `packed` | Items packed |
| `out_for_delivery` | On the way (delivery orders) |
| `ready_for_pickup` | Ready at the counter (pickup orders) |
| `completed` | Delivered or picked up |
| `cancelled` | Cancelled by customer or store |

## 1.8 Glossary

| Term | Meaning |
|---|---|
| TOC | Turnover Center, the shop's billing software |
| Supabase | Hosted backend: PostgreSQL database, login, file storage, edge functions |
| Edge function | Small server program on Supabase, called over HTTPS |
| RLS | Row Level Security: database rules that decide who can read/write each row |
| RPC | A database function the apps call directly (for example `place_order`) |
| Migration | A numbered SQL file that changes the database; applied once, in order |
| FCM | Firebase Cloud Messaging, used to send push notifications |
| OTP | One-time password sent by SMS for customer login |
| Publishable key | Public Supabase key used inside the apps (safe to ship) |
| Secret key | Private Supabase key with full access (never in apps; only on servers or the shop PC) |
| Stitch | Google's AI design tool used to produce the screen designs in `branding/screens` |
| ProfileId | The shop's ID inside Turnover Center. SAT MART is **1317** |
