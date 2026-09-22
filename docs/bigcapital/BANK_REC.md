# Bank Rec (Books)

Native tick-off of **bank statement lines against the bank GL**. Rec never posts journals and never writes `accounts_transactions`.

Work lives in the Bigcapital fork (`astrans-main`). Tenant tables: `bank_reconciliations`, `bank_reconciliation_lines`.

## What is in Rec

One Rec = one **bank** account + one date range.

| Source | Bank-hit date |
|--------|----------------|
| Payment received bank transfer / bank deposit | `paymentDate` |
| Cash marked deposited | cashflow `TransferFromAccount` date |
| PD cheque realized | realize date |
| Expense / vendor payment from that bank | `paymentDate` |
| Money in/out, bank transfer, sale receipt to bank, refund from bank, journal line on that bank | that document’s date |

**Never in Rec:** agent cash, Undeposited Funds, Cheques in Hand, pending/deposited (not realized) PDCs, invoices themselves.

Deposits and Other Credits = bank **debits**. Cheques and Payments = bank **credits**.

## Create / save / close

- One **draft** per bank. Opening New while a draft exists resumes that draft.
- First Rec beginning balance = GL of that bank **before** start date. Later Recs use the last Rec ending balance.
- Start date after the first Rec is locked to the day after the last Rec `end_date`.
- Month is blocked unless the previous month has a closed Rec, **except** when the bank has no debit and no credit in the gap (empty months may be skipped).
- **Leave & Save** keeps ticks. Documents stay editable.
- **Reconciliation Now** closes only if **balance difference is exactly 0.00** (server-checked, 2 decimals).
  - Cleared balance = beginning + cleared deposits − cleared payments
  - Difference = statement ending − cleared balance
- Uncleared lines roll into the next Rec. A GL row that was ticked on a **closed** Rec never appears again.

## Reopen

Reopen **only the last closed Rec** for that bank. Older months only after later months are reopened. Ticks stay. Locks lift because they are computed from closed status.

## Locks and seals (no GL change)

Not stock Transactions Locking (that locks by date across all sales).

- If a document’s **bank GL line** is ticked on a closed Rec → no edit, no delete. Message: reopen the last Rec for that bank first.
- Payments: red **Cleared** seal when that payment’s bank-hit line is on a closed Rec. Already-reconciled payments stay locked even if the invoice is not.
- Invoices: red **Payment Received** seal and invoice uneditable **only if** `dueAmount = 0` **and** every allocating payment (Payment Received or realized PD cheque) is bank-cleared on a closed Rec. Cash still in hand, PDC not realized, or an uncleared bank line → no invoice seal.

## What Rec does not touch

Payment/PDC/cash-in-hand posting, VAT, Quotations, Plaid matching, credit-note reconcile, hashed-SPA remounts.

Tenant migration: `20260923000001_create_bank_reconciliations.ts`. Shipped with fork `89addc4b6` plus tenant migrate on both tenant DBs.
