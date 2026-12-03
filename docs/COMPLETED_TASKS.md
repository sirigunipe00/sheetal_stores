# Sheetal Stores — Completed Tasks Tracker

**Project:** Sheetal Mart Store App (`sheetal_stores`)  
**Related apps:** `sheetal_icecream` (customer/admin), `sheetal_driver_app` (delivery partner)  
**Backend:** Supabase `kmiuxdaaznmzdbhmrmmh`  
**Period covered:** 30 Nov 2026 – 2 Dec 2026  
**Status:** All items below are **DONE**

---

## 1. Store App Foundation

### 1.1 Create Store App (Login & Order Acceptance)
- Built Flutter store app connected to the same Supabase project as customer and driver apps.
- Separate store staff login per warehouse/store.
- Store can **Accept** or **Reject** an incoming order.
- **60-second** response window from order assignment.
- **Auto-accept** setting: when ON, order is accepted after 1 minute if no manual action.
- Reject path for unavailable stock.
- Audible **buzzer** when a new order arrives.

### 1.2 Connection Error Messaging
- Replaced raw/technical auth errors with a clear **“Connection error”** style message for network/login failures.

### 1.3 Auto Store Code (Admin Create Store)
- Removed manual store-code input from admin create-store flow.
- Codes auto-generated (e.g. ARL-1, ARL-2…).

### 1.4 Invoice Print & Download
- Added print and download invoice options on orders for future reference.
- Later restricted: print/download show **only after store accepts** the order (not before).

### 1.5 App Icon
- Applied `assets/sheetal_store.png` as the store app launcher icon.

### 1.6 Auth Screen UI Polish
- Improved login/register visuals with background and store-style animations.
- Later cleaned up: removed unnecessary icons, marked animation, and Sheetal Store logo from login/registration screens.

### 1.7 No Self-Registration for Stores
- Store accounts are **not** self-registered by staff.
- Admin creates store + login credentials in the **admin panel** (`sheetal_icecream`).
- Staff receive credentials and log into the store app only.

### 1.8 Sheetal Mart In-App Logo
- Added Sheetal Mart logo usage inside store/driver screens for brand consistency (launcher icons left as-is).

---

## 2. Order Lifecycle & Screens

### 2.1 Packing → Partner Pickup Flow
- After accept, store marks packing complete (**Ready / Mark Ready**).
- Delivery partner then updates status (picked up / out for delivery / delivered) from the driver app.

### 2.2 Correct Driver Notify Timing
- **Before:** nearby drivers got push before store acceptance (wrong).
- **After:** drivers are notified **only after the store accepts**.
- 1-minute timer shown beside order number while pending.

### 2.3 Orders Pipeline Stages
Implemented store order stages:
- **Preparing** — accepted / packing (pending accept also lands here after Incoming tab removed).
- **Ready** — store marked packed (stock deducted).
- **Picked Up / Out for delivery** — partner picked up / on the way.
- Delivered kept out of main Orders tabs (history covers completed).

### 2.4 Remove Incoming Tab
- Removed separate **Incoming** tab.
- New/pending and accepted orders show under **Preparing**; rest of flow unchanged (Ready → Picked Up).

### 2.5 Remove Delivered Tab from Orders
- Delivered removed from Orders bottom/stage tabs; use history/order history instead.

### 2.6 Order Detail Screen
- Tapping an order opens full order details for store staff.

### 2.7 History Filters & Pagination
- History shows **only that store’s** orders.
- Filters: **Today / Yesterday** (and related date filters as implemented).
- Initial fetch **20** rows with **pagination** (no hard 100-only load).

### 2.8 Bottom Navigation Restructure
- Nav: **Dashboard (Orders entry) · Inventory · Orders · Store**.
- Dashboard packing illustration used instead of stove image.
- Settings screen aligned to provided UI reference.

---

## 3. Store Hub / Store Tab

### 3.1 Hub Tiles: Inventory, Reports, Orders History
- Added hub tiles for **Inventory**, **Reports**, and **Orders History**.
- Tap navigates to the matching screens (UI matched to provided images).

### 3.2 Logout Placement
- Removed logout from top/header area.
- Logout placed at the **end/bottom** of the Store screen.

### 3.3 Hub Layout Fixes
- Removed unnecessary scrolling on Store hub.
- Reduced extra padding so tiles fit one screen.
- Renamed **Most Products Sale Data** → **Top Sale**.
- Tightened horizontal/vertical spacing between hub icons.
- Applied logout UI treatment consistent with hub redesign.

### 3.4 Store Hub Content Cleanup
- Removed **Vendors** from Store hub.
- **Team** shows logged-in admin/staff for that store.
- **Analytics** shows full store analytics snapshot.
- **Riders Data** lists riders registered/linked to that store (with approve flow).

---

## 4. Inventory & Stock

### 4.1 Inventory Navigation & Stock List
- Inventory screen shows products for the logged-in store from `warehouse_inventory` (warehouse/store id).
- Sticky search bar while scrolling.

### 4.2 Stock Deduction on Pack Ready
- When store marks order **Ready / Packed**, inventory qty decreases by ordered quantities for that store.

### 4.3 Add Product (then reverted per request)
- Temporarily added “Add product” for store-owned inventory.
- Later **removed Add Product button** — inventory is view/stock-only; admin/warehouse flow supplies stock.

### 4.4 Inventory UI Cleanup
- Removed red-marked UI elements from inventory.
- Stock Data screen: removed dropdown selection / simplified form as requested.
- Guided preferred approach for adding inventory (admin/warehouse-centric vs store add).

---

## 5. Riders / Delivery Partners

### 5.1 Driver Registration Store Selection
- Drivers choose which store they work for during registration.
- Store dropdown uses warehouses/stores list.

### 5.2 Store Manager Approve Riders
- Riders pending under a store appear for manager approval.
- Only **approved** riders appear in assignable/approved rider lists.

### 5.3 Riders Data Screen
- Shows riders for the store with filters (Approved / Pending / Active / Inactive).
- Rider detail / documents / related order views as implemented in suite.

### 5.4 Set Inactive Explained & Behavior
- **Set Inactive** on Riders Data sets the partner **offline** (`is_online = false`), not “delete account”.
- Inactive riders do not appear as online assignable partners; Active = online approved riders.

### 5.5 Manual Rider Assign (Online Only + Freeze)
- If no driver has accepted yet, store can assign from dropdown.
- Dropdown lists **only online** approved partners.
- After assignment, dropdown becomes **read-only / frozen** (Assigned lock UI).
- Backend also rejects assign if rider is offline / already assigned (via `store_assign_driver_push.sql` version).

### 5.6 Push to Manually Assigned Partner
- Implemented `notify-assigned-driver` edge function + `request_assigned_driver_push`.
- `store_assign_order_driver` calls push after assign.
- Driver app handles `delivery_assigned` (notification + open active trip, no Accept/Reject).
- **SQL to run:** `supabase/store_assign_driver_push.sql`  
- **Deploy:** `supabase functions deploy notify-assigned-driver --no-verify-jwt`

---

## 6. Push Notifications & Buzzer (Store)

### 6.1 Killed-App / Background Push
- Fixed store not receiving new-order push when app is not in foreground/background (killed).
- FCM token saved on `store_accounts`; edge function `notify-store-order` + DB trigger path.

### 6.2 Single Notification + Mandatory Alert Sound
- Removed duplicate notifications (system FCM + local double card).
- Switched to reliable **data-oriented** handling + local alert with **store_buzzer**.
- Alert sound is mandatory so store staff notice new orders.

### 6.3 Loop Buzzer Until Accept
- On new-order notification, in-app buzzer loops like the live app alert.
- Continues until staff **accepts** (or equivalent stop path).

### 6.4 Stop Buzzer Immediately on Accept
- Fixed bug where buzzer kept ringing after accept.
- Accept path stops buzzer, cancels insistent notifications / related flags.

---

## 7. Store Timeout Rules (Backend)

### 7.1 Auto-Accept ON → Accept After 1 Minute
- `process_store_timeouts`: if store auto-accept enabled and no response in 60s → **auto-accept**.

### 7.2 Auto-Accept OFF → Cancel After 1 Minute
- If auto-accept disabled and no response in 60s → **cancel** order.
- Customer is informed order is cancelled (notification/status path as wired).

### 7.3 Remove Next-Store Reassignment
- Removed “move to next nearest store” after timeout.
- Order stays with the assigned store until accept/reject/timeout cancel — no hop to another warehouse.

---

## 8. Reports & Analytics

### 8.1 Reports Screen Data
- Reports screen shows store operational/report snapshot data for the logged-in warehouse.

### 8.2 Remove Orders per Hour
- Removed **Orders per Hour** section entirely from Reports screen.

### 8.3 Top Sale / Analytics
- Top Sale (formerly Most Products Sale) and Analytics screens available from Store hub.

---

## 9. Warehouses / Store List Cleanup (Ops)

### 9.1 Why Deleted Stores Still Showed
- UI lists come from **`warehouses`** table (and related active filters), not only deleting `store_accounts`.
- FK constraints on orders (and related tables) blocked hard delete until reassignment.

### 9.2 Keep Only HYD-CENTRAL
- Reassigned linked data from ARL-1 / ARL-2 / ARL-3 to **HYD-CENTRAL**.
- Deleted the three ARL warehouses so only HYD-CENTRAL remains in the store list.

---

## 10. Responsive Design (All 3 Apps)

### 10.1 Shared Responsive Helpers
- Added responsive helpers + MaterialApp text/scale clamps in:
  - `sheetal_stores`
  - `sheetal_driver_app`
  - `sheetal_icecream`

### 10.2 Screen Hardening
- Store: shells/grids for small and large phones.
- Driver: key screens overflow protection.
- Customer/admin: key shells overflow protection.
- Analyzed all three apps after changes.

---

## 11. Bug Fixes & Support Items

### 11.1 `linkStore` Missing Method
- Fixed `StoreSession.linkStore` / link-store screen compile error; verified.

### 11.2 In-Store Data Layout Crash
- Fixed `RenderBox was not laid out` / `hasSize` crashes on `in_store_data_screen.dart` Column/Container.

### 11.3 Connection Error Diagnosis
- Investigated login/connection failures and clarified causes (network/auth/config).

### 11.4 Database Tables Explained
- Documented/explained which Supabase tables are used for what (orders, warehouses, inventory, drivers, store_accounts, alerts, etc.).

---

## 12. Deploy Notes (Still Apply When Going Live)

| Item | Action |
|------|--------|
| Manual assign → rider push | Run SQL: `supabase/store_assign_driver_push.sql` |
| Edge function | `supabase functions deploy notify-assigned-driver --no-verify-jwt` |
| Store order push | Ensure `notify-store-order` deployed + Firebase secrets set |
| Timeout cancel/accept | Ensure latest `process_store_timeouts` SQL applied (no next-store) |
| FCM | Store & driver apps must have notification permission + saved `fcm_token` |

---

## Quick Checklist (for your tracking)

- [x] Store app login & accept/reject + 60s timer
- [x] Auto-accept / auto-cancel (no next-store hop)
- [x] Buzzer on new order; stop on accept
- [x] Killed-app FCM for store new orders
- [x] Single notification + buzzer sound
- [x] Driver notify only after store accept
- [x] Preparing → Ready → Picked Up flow
- [x] Invoice print/download after accept
- [x] Inventory view + stock deduct on Ready
- [x] Store hub: Inventory / Reports / Orders History + logout at end
- [x] Riders approve + Active/Inactive
- [x] Manual assign: online-only + freeze after assign
- [x] Push to manually assigned rider (code ready; SQL + function deploy)
- [x] Reports without Orders per Hour
- [x] Only HYD-CENTRAL warehouse left
- [x] Responsive all 3 apps

---

*Last updated: 3 Dec 2026*
