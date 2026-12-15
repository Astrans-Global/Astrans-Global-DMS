# Phase 2 — Collections, cheques, and aging

Work lives in the **Bigcapital fork** (`astrans-main`). This file is the DMS-side map.

Rollback: git tag `astrans-books-pre-phase2` on the fork, plus a tenant MySQL dump. Tags do not undo migrations.

## What was added

- **Contacts → Agents** — simple list. Saving creates a Cash child under Undeposited Funds.
- **Payments Received** — area first, then customer. Methods: Cash / Bank transfer / Bank deposit / Post-dated cheque.
  - Cash: agent required; deposit account is the agent’s cash account.
  - Bank methods: bank account required.
  - PD cheque: saves a **cheque document**, not a payment received. Cheque leftover goes to Customer Advances (no Excess Payment dialog).
- **Sales → Cash in hand** — undeposited cash, one row per invoice allocation. **Mark deposited** on one payment: native bank transfer (`TransferFromAccount`) Dr bank Cr agent cash.
- **Sales → Cheques in hand** — pending / deposited / realized / returned. Deposit is status only. Realize posts Dr Bank, Cr Cheques in Hand, and moves any leftover from Customer Advances to Accounts Receivable. Returned on a pending or deposited cheque deletes the receive journal and puts the invoices back as unpaid. **Marked realized by mistake** (realized cheques only) deletes that realize journal, drops the line from a draft bank reconciliation, then runs the same return. A closed bank reconciliation blocks the action until it is reopened, whether the realize line is ticked or the realize date simply falls inside a closed period for that bank. The action needs the Delete permission on Payments Received. Both the realize and receive journals are deleted (not re-posted) and the invoice paid amounts are restored. There is no bank-fee field. Excel + PDF of the filtered list.
- **Reports** — Outstanding Aging Summary and RD Outstanding Aging Summary replace A/R Aging in the menu (old route kept). Same buckets including 61-80, 81-90, 91-120. Customer Balance Summary can filter by area.

## COA (seeded on tenant migrate)

| Slug | Name | Type | Code |
|------|------|------|------|
| `cheques-in-hand` | Cheques in Hand | Other current asset | 1715 |
| `customer-advances` | Customer Advances | Other current liability | 2310 |

Agent cash accounts are **not** seeded globally; each agent creates a Cash child of Undeposited Funds.

## Bank Rec

See [BANK_REC.md](./BANK_REC.md). Tick-off of bank GL lines only. No new journals. Close only when the difference is 0.00. Reopen last closed Rec only.

## Tenant migrations

1. `20260920000001_create_sales_agents_and_payment_method.ts`
2. `20260920000002_create_pd_cheques.ts`
3. `20260920000003_collection_document_numbers.ts`
4. `20260923000001_create_bank_reconciliations.ts`
5. `20261214000001_supplier_notes_vat_and_disallowed.ts` — supplier note kind, supplier-note VAT snapshot, and bill disallowed VAT. See [VAT_SL_1B.md](./VAT_SL_1B.md). Supplier credit notes are usable up to their full value including VAT (from the VAT snapshot). Debit notes cannot be refunded or contain stock items. The apply and refund counters are now updated by subscribers. No new migration.

Run on the VM after shipping the fork (`python deploy/bigcapital/deploy-fork.py` plus tenant migrate as usual).

## Collection document numbers

Numbers are always assigned on the server. The settings cog / manual number is hidden.

| Type | Example | Notes |
|------|---------|--------|
| Cash in hand | `CIH-00001` | Unique at collection. Deposit keeps this ID. |
| Bank transfer | `PAY-00001-BT` | Money already in a bank. |
| Bank deposit | `PAY-00001-BD` | Money already in a bank. Quick Payment Receive uses this series. |
| Post-dated cheque | `CHC-000001` | `CH` + first letter of the customer's area, then six digits. Colombo → `CHC-000001`, Kandy → `CHK-000001`. Areas that start with the same letter share one sequence so IDs stay unique. Physical cheque number is still entered separately. |

Each method has its own sequence, so `PAY-00001-BT` and `PAY-00001-BD` can both exist. Depositing cash or realizing a cheque does not mint a second number.

## Out of scope

VAT on collections, Quotations, a real bank bounce after the money has cleared (the only correction is **Marked realized by mistake**), Card, deleting stock A/R Aging.
