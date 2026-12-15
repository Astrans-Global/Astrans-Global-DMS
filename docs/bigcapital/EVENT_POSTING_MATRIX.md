# DMS event → Bigcapital posting matrix

Contract between **Astrans DMS** (operations) and **Bigcapital** (accounting + inventory valuation).

Every row is an **event ledger** posting: stock and/or money effects.

| # | DMS operational event | Stock effect | Money / GL effect | Bigcapital document / posting |
|---|----------------------|--------------|-------------------|-------------------------------|
| 1 | Sale confirmed (order → invoice) | Decrease inventory (if stock item) | Dr AR (what customer owes); Cr Sales / Inventory / COGS at **lot cost**; Cr VAT Control (output); Dr/Cr **4410 Selling price variance** = Secondary P&L | Sales Invoice (+ inventory COGS) |
| 2 | Customer collection received | None | See Phase 2 journals below | Customer payment / receive payment / PD cheque |
| 3 | Purchase / GRN + supplier bill | Increase inventory | Dr Inventory (or Expense); Dr VAT Paid/input; Cr AP | Purchase bill / bill + inventory receipt |
| 4 | Supplier payment made | None | Dr AP; Cr Bank/Cash | Vendor payment |
| 5 | Stock issued to van / route / branch | Transfer or issue between warehouses | Usually no P&L if pure transfer; inventory locations change | Inventory transfer / warehouse transfer |
| 6 | Stock returned from customer / van | Increase inventory (if restockable) | Reverse or credit-note sales/COGS/VAT as applicable | Credit note + inventory adjustment |
| 7 | Stock write-off / damage | Decrease inventory | Dr Expense / COGS; Cr Inventory | Inventory adjustment + journal if needed |
| 8 | Expense recorded (fuel, rent, salary) | None | Dr Expense; Cr Bank/AP/Cash; VAT if taxable | Expense or bill |
| 9 | Bank / cash transfer | None | Dr Bank A; Cr Bank B | Transfer / journal |
| 10 | Manual adjustment | Optional | Balancing debits/credits | Manual journal |
| 11 | Opening balance load (cutover) | Opening stock qty/value | Opening AR/AP/banks/equity/VAT | Opening balances / opening journal |
| 12 | Supplier credit note (stock return / price reduction) | Decrease inventory (stock lines) | Dr AP (value + VAT); Cr Inventory/Expense (value); Cr VAT tax payable. Usable for apply/refund = full value incl. VAT | Vendor credit (`note_kind=credit`) |
| 13 | Supplier debit note (owner does not use) | None. Inventory items blocked | Dr Expense; Dr VAT; Cr AP. Cannot be applied or refunded | Vendor credit (`note_kind=debit`) |

Row 3 says Dr VAT Paid / input; Cr AP, but the code posts the bill by the entered total (see gate G0/G1). To be reviewed by the accountant.

## Phase 2 collections (Books)

Collections never post VAT. Journals are always balanced.

| Event | Journal | Notes |
|-------|---------|-------|
| Cash collection | Dr agent Cash (child of Undeposited Funds); Cr AR | Agent required. Invoice `dueAmount` drops. Excess uses stock Excess Payment dialog (customer credit on CBS immediately). |
| Bank transfer / bank deposit | Dr selected bank; Cr AR | No agent. Hits CBS immediately. |
| PD cheque receive | Dr Cheques in Hand (face); Cr AR (allocated); Cr Customer Advances (overpay) | Own document (`pd_cheques`), not Payments Received GL. Outstanding due drops by allocated amount. CBS does **not** show cheque leftover until realized. |
| Cash mark deposited (one payment) | Native `TransferFromAccount`: Dr bank; Cr that agent cash | AR already moved; do not post AR again. |
| PD cheque deposited | **No GL** | Status + bank hint only. |
| PD cheque realized | Dr bank (chosen now); Cr Cheques in Hand (face). Then Dr Customer Advances; Cr AR for parked overpay | Realize date asked (default today). Overpay now visible on CBS. |
| PD cheque returned (Pending or Deposited) | Reverse receive (delete the Dr Cheques in Hand / Cr AR / Cr Customer Advances journal); restore invoice paid amounts | A Realized cheque can only be undone through **Marked realized by mistake** (next row). |
| PD cheque marked realized by mistake (Realized only) | Delete the realize journal (Dr Bank / Cr Cheques in Hand, and Dr Customer Advances / Cr AR if there was an overpay); delete the receive journal; restore invoice paid amounts; status becomes Returned | Nothing is re-posted: no GL remains for the cheque. Draft Rec lines for the realize entry are dropped. Blocked if the realize entry is ticked on a closed Rec, or its date falls inside a closed Rec period for that bank, until that Rec is reopened. Needs Delete on Payments Received. |

Aging:

- **Outstanding Aging Summary** — invoice-level remaining AR. Buckets: 0-30, 31-60, 61-80, 81-90, 91-120, 121-150, 151-270, 271-360, >360. Days from **invoice date**. Fully cheque-paid invoices drop off until Returned.
- **RD Outstanding Aging Summary** — same buckets. **Actual due** = invoice amount minus money that has reached a **bank**.
- Stock A/R Aging Summary stays in code but is unlinked from the Reports menu.
- Customer Balance Summary gains an **area** filter. No extra undeposited columns.

RD Collection, RD Sales and RD Sales Breakdown are read-only reports. They post nothing. RD Collection counts money by when it reached a bank (bank transfer / deposit on the payment date, cash on mark-deposited, cheque on realize), so it follows the rows above. See [RD_REPORTS.md](./RD_REPORTS.md).

Bank Rec (Books) ticks existing bank GL lines. It does **not** post, reverse, or rewrite any journal in this matrix. Cash hits the bank on deposit; PD cheques hit the bank on realize. See [BANK_REC.md](./BANK_REC.md).

## Posting rules (v1)

1. **DMS never posts silently to GL** without a mapped event above.  
2. Prefer **Bigcapital native documents** (invoice, bill, payment, transfer) over raw journals.  
3. Journals are for exceptions only.  
4. VAT: every taxable sale/purchase must carry the configured SL VAT rate and hit VAT accounts.  
5. Idempotency: each DMS event ID posts at most once (store Bigcapital document ID on the DMS event).  

## Integration approach

```text
Astrans DMS event (committed)
  → Adapter validates mapping
  → Bigcapital API / document create
  → Store external_id + status on DMS event
  → Failures go to retry / ops alert queue (batched, short jobs)
```

If Bigcapital API coverage is incomplete for a row, use:

1. Document type that exists, or  
2. Controlled journal with same economic effect, documented in this matrix.

## Out of scope for Bigcapital (ops only in DMS)

- Route planning / salesman beat  
- Van load sheet UX  
- Credit limit enforcement in the field  
- Territory hierarchy screens  
- Delivery scheduling UI  

Those create events that **still** must land in this matrix when stock or money moves.
