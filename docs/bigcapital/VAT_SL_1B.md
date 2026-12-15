# Sri Lanka VAT — decision 1B

User decision: **1B** — custom Sri Lanka VAT return / schedules inside Astrans Books (not only generic tax).

Every sales invoice is booked as VAT after the header discount. **VAT vs Non-VAT on download is print-only** (`InvoiceStatutoryDownload`). Customer VAT status is whether a 9-digit TIN is saved on `contacts.tin_number`.

This report **does not post journals** and **does not upload to IRD / RAMIS**.

## Phase A (already in books)

Already covered by Bigcapital config:

- VAT rate on sales/purchases
- Postings to VAT Control / VAT Paid
- Sales Tax Liability Summary (GL totals by rate)

Do not block Books deploy on RAMIS UI.

## VAT Schedule

**Reports → Taxes → VAT Schedule** (`/financial-reports/vat-schedule`).

Read-only module on existing snapshots:

- Output: `sale_invoice_vat_records` (written when the invoice is **Delivered**)
- Input: `bill_vat_records` (written when the bill is **Opened**)
- Credit notes you issue: opened **sales** credit notes (`Issued by Me = Y`)
- Supplier notes: opened vendor credits (`Issued by Me = N`), credit or debit. A note opened before its VAT snapshot exists is listed with flag `VAT not on this note` and VAT 0. Draft notes are omitted.

### Tabs

| Tab | Source | RAMIS |
| --- | --- | --- |
| Summary | Net of the period | Working check |
| S01 Output | Delivered invoices with `isVatCustomer` (customer TIN at delivery) | One tax-invoice line each |
| S01 Inclusive | Delivered invoices with no customer TIN | Audit list. RAMIS export collapses to **one line per VAT rate** with dummy TIN `100902885`, invoice date = period end, invoice no `INCL01_{periodCode}` |
| S02 Local purchases | Opened bills | Tax invoice no = bill **Reference**. Supplier TIN = vendor `tin_number`. **Disallowed VAT** is the optional amount on the bill (default 0) |
| S04 Credit and debit notes | Published sales credit notes and opened supplier notes | Sales: original invoice from the first applied invoice, else the credit-note **Reference**. Supplier: applied bill reference, else the note **Reference**. `Issued by Me` is Y for notes you issued and N for supplier notes |

### Supplier note journals (opened documents only)

VAT uses the org default rate (`astrans_ops.default_vat_rate_percent`, fallback 18), on the VAT-excluded amount after line and header discounts — the same figure as `bill_vat_records`. A **credit** note can be applied to a bill or refunded up to its full value including VAT (value after discounts and adjustment, plus the VAT snapshot). Notes opened before the VAT snapshot existed have no VAT row and keep their old limit. A **debit** note cannot be applied to a bill, cannot be refunded, offers no usable credit, and cannot contain stock (inventory) items. Service and expense lines are allowed. Note VAT is calculated line by line, the same way bills do it.

- Supplier **credit** note: Dr Accounts payable (value + VAT), Cr expense or inventory (value), Cr tax payable (VAT). Stock return stays as it already works.
- Supplier **debit** note: the opposite journal (Dr expense, Dr tax payable, Cr Accounts payable). No stock movement.

The VAT Schedule does not post these journals. Opening or editing the note does.

### Net payable

`output VAT` − `VAT on notes you issued` − (`local input VAT` − `disallowed VAT` − `VAT on supplier credit notes` + `VAT on supplier debit notes`).

A supplier credit note increases what you owe, because less input VAT was claimed. A supplier debit note decreases it. Positive = payable. Negative = refundable.

Nothing to file for imports (S03), deemed input (S05, not applicable from 1 June 2021), goods exports (S06), or service exports (S07).

### Exports

- **Excel** — accountant workbook (Summary, S01 VAT customers, S01 Inclusive detail, S01 RAMIS, S02, S04)
- **RAMIS CSV** per schedule — IRD column order, dates `MM/DD/YYYY`, filename  
  `TIN_VAT_SCHEDULEnn_PeriodCode_YYYYMMDD_ORIGINAL_V1.csv`  
  Period code: monthly `YY + quarter + monthOfQuarter` (example July 2021 = `2131`); quarterly `YY + quarter + 0`

IRD references: [schedules](https://www.ird.gov.lk/en/downloads/sitepages/schedules.aspx), [VAT 2025 guide](https://www.ird.gov.lk/en/eServices/Lists/FilingReturns/Attachments/5/Quick_Guide_VAT_2025_V3.pdf).

### Data rules

- **Vendor TIN** — same 9-digit `contacts.tin_number` field as customers; required for a clean S02
- **Bill Reference** — treat as the supplier tax-invoice number (no extra bill column in v1)
- **Missing data** — rows still appear, flagged `Missing TIN` / `Missing tax invoice no` / `Missing original invoice no` / `VAT not on this note`
- **Old delivered invoices** without a snapshot — the report backfills `sale_invoice_vat_records` from current invoice amounts + current customer TIN before it calculates

### Out of scope (later)

S03 imports, S05 deemed input, S06/S07 exports, SSCL, WHT, SVAT, APIT, government dummy TIN `100902877`, a switch that turns those schedules on later, RAMIS e-Services upload, draft / pending / reserved / invoiced-not-delivered sales.

## Accounts already present in Astrans books

- VAT Control Account (BS)
- VAT Paid (TB)
- WHT Receivable

Keep these names in Bigcapital so reports stay familiar.
