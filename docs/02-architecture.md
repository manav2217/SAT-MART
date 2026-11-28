# 2. Architecture

The diagrams use Mermaid. They render on GitHub and in VS Code (with a Mermaid preview extension).

## 2.1 System diagram

```mermaid
flowchart LR
    subgraph Shop["Shop PC (Windows)"]
        TOC[("Turnover Center<br/>SQL Server")]
        AGENT["Sync agent<br/>(Python, planned)"]
        TOC -- "read-only SQL" --> AGENT
    end

    subgraph Supabase["Supabase cloud"]
        DB[("PostgreSQL<br/>tables + RLS + RPCs")]
        AUTH["Auth<br/>(phone OTP, email)"]
        STORE["Storage<br/>product-images"]
        FN["Edge functions<br/>create-order, verify-payment,<br/>razorpay-webhook, notify"]
        RT["Realtime<br/>(live changes)"]
    end

    APP["Customer app<br/>Android / iOS"]
    DASH["Owner dashboard<br/>Flutter Web on Cloudflare Pages"]
    RZP["Razorpay"]
    FCM["Firebase Cloud Messaging"]
    PIN["India Post pincode API"]

    AGENT -- "upsert items (secret key)" --> DB
    APP -- "publishable key + user login" --> DB
    APP --> AUTH
    APP --> FN
    APP -- "checkout" --> RZP
    APP -- "pincode lookup" --> PIN
    DASH --> DB
    DASH --> AUTH
    DASH --> STORE
    FN --> DB
    FN -- "create order / verify" --> RZP
    RZP -- "webhook" --> FN
    DB -- "trigger via pg_net" --> FN
    FN -- "push" --> FCM
    FCM --> APP
    FCM --> DASH
    RT --> APP
    RT --> DASH
```

## 2.2 Placing an order

The app never decides prices. The server reads current prices and stock from the `items` table.

```mermaid
sequenceDiagram
    participant C as Customer app
    participant F as create-order (edge function)
    participant D as Database
    participant R as Razorpay

    C->>F: items, fulfilment, payment method, address, note
    F->>D: rpc place_order(...)
    D-->>D: check store open, stock, min order, pincode<br/>calculate prices + delivery fee
    D-->>F: order (status placed or pending_payment)
    alt payment = online
        F->>R: create Razorpay order (amount in paise)
        F->>D: insert payments row (status created)
        F-->>C: order + Razorpay details
        C->>R: open Razorpay Checkout
        R-->>C: payment id + signature
        C->>F: verify-payment
        F->>D: rpc mark_order_paid (order becomes placed)
    else payment = cod
        F-->>C: order (status placed)
    end
    C-->>C: clear cart, open order details
```

If Checkout fails or the customer closes it, the app cancels the unpaid order (`cancel_my_order`) and keeps the cart so they can try again.

## 2.3 Payment confirmation (two paths)

```mermaid
flowchart TD
    P["Customer pays in Razorpay Checkout"] --> A["App calls verify-payment<br/>(checks signature)"]
    P --> W["Razorpay calls razorpay-webhook<br/>(payment.captured / payment.failed)"]
    A --> M["mark_order_paid"]
    W --> M
    M --> O["orders.payment_status = paid<br/>status pending_payment → placed"]
```

The webhook is a backup in case the app closes before it calls `verify-payment`. Marking paid twice is safe.

## 2.4 Order status updates and notifications

```mermaid
sequenceDiagram
    participant S as Dashboard (staff)
    participant D as Database
    participant N as notify (edge function)
    participant G as Firebase (FCM)
    participant C as Customer phone
    participant W as Dashboard browsers

    S->>D: update orders.status
    D-->>D: trigger orders_notify<br/>(pg_net HTTP call with webhook secret)
    D->>N: order_id, status, old_status
    alt new order or customer cancelled
        N->>G: push to dashboard tokens
        G->>W: "New order #1042"
        D-->>D: trigger log_staff_notification<br/>(row in staff_notifications → bell)
    else store moved the order
        N->>G: push to customer's tokens
        G->>C: "Your order is packed"
    end
```

Both apps also listen to Realtime, so open screens update without a refresh.

## 2.5 Turnover Center sync (planned)

```mermaid
flowchart LR
    T[("TOC database<br/>ItemMaster, Stock,<br/>Company, Generic")] -->|"SELECT (toc_items.sql)"| S["sync.py<br/>every 5 min"]
    C["CSV export<br/>(manual option)"] --> S
    S -->|"upsert by external_id"| I[("items")]
    S -->|"create missing"| K[("categories")]
    S -->|"items not in TOC → discontinued"| I
    S -->|"start / finish / error"| R[("sync_runs")]
    R --> D["Dashboard → Sync page"]
```

Details and current blockers: [07-turnover-center-sync.md](07-turnover-center-sync.md).

## 2.6 Login

| User | Method | Notes |
|---|---|---|
| Customer | Phone number + SMS OTP (Supabase Auth) | Only the configured test number works now |
| Owner / staff | Email + password (Supabase Auth) | `profiles.role` must be `owner` or `staff` |

A new Auth user automatically gets a `profiles` row (trigger `on_auth_user_created`) with role `customer`.

## 2.7 Live updates (Realtime)

Tables published to Realtime: `orders`, `items`, `categories`, `store_settings`, `staff_notifications`.

| Screen | Listens to |
|---|---|
| Customer: catalog screens | `items`, `categories`, `store_settings` (reloads on change) |
| Customer: My orders, Order details | `orders` (own rows) |
| Dashboard: Orders, bell | `orders`, `staff_notifications` |
