# RD reports (Books)

Three monthly reports for the RD distributor files. They only **read** Books. They never post, change or reverse a journal. See [EVENT_POSTING_MATRIX.md](./EVENT_POSTING_MATRIX.md) for what does post.

Menus: **Reports > Sales** (RD Sales, RD Sales Breakdown) and **Reports > Collections** (RD Collection). Code lives in the Bigcapital fork (`astrans-main`), `packages/server/src/modules/FinancialStatements/modules/RdReports`.

## What each report does

### RD Collection

Money that **reached a bank** in the chosen month, by bank and by area, with an Excel download.

- Bank transfer / bank deposit: counted on the payment date, in the bank chosen on the payment.
- Cash: counted only once **marked deposited**, on the deposit date, in the bank it was deposited to. Cash still in hand is left out.
- Post-dated cheque: counted only when **realized**, on the realize date, in the bank chosen at realize. Pending and deposited cheques are left out.
- A payment with no payment method is counted only if it already sits in a bank.
- Area is the customer's area **today**. If a customer moves to another area, older months change with them.
- Overpay that is not allocated to an invoice, and money from customers with no area, are listed separately and kept out of the area columns.
- No VAT. Bank short names can be set so columns stay narrow.

### RD Sales

Outlet-wise sales for the month, one Excel file per area (a zip when more than one area), filled into the Outlet Wise RD template.

- Uses **delivered** invoices dated in the month. Issued credit notes in the month are subtracted (net). Values include VAT.
- Each item is matched to a template row: first the saved item map, then item code = template part number, then the same description. Items with no match are listed as omitted and left out of the file. An item can be marked skipped on purpose; "Automatic" removes a saved choice.
- If an item's pack size differs from the template's, litres follow the template and a warning is shown.
- Customers are sorted by name and placed in the template's customer columns. If an area has more customers than the template has columns, the download stops and asks you to add columns to the template.
- Customers whose net quantity and value are zero are left out. Customers with no area are listed on screen but never appear in a file.
- Area settings fill the header: sales person, distributor (falls back to the organization name), area and month (month and year).

### RD Sales Breakdown

One sheet per month showing, for each area block, **Primary** (stock bought) and **Secondary** (stock sold) in litres and value across six groups: PCMO, DEO, MCO, INDUSTRIAL, GEAR OIL, GREASE. It also prints the invoice count per area.

- Primary: opened supplier bills (GRNs) dated in the month that you have **assigned to an area**, inventory items only. Litres = quantity x pack size in litres. Value = quantity x net unit cost (after discounts, VAT taken out using the bill's saved VAT rate, or the default VAT rate setting if none was saved; a warning names GRNs that had no saved VAT record). A picked bill dated outside the month is shown as stale and not counted.
- Secondary: the same delivered-invoice figures as RD Sales, grouped by the **template row type**. Litres use the template pack size; a template row with no pack size counts 0 litres and shows a warning.
- Each item's group comes from its subcategory (set under the breakdown settings) or is guessed from the subcategory name. It must be one of the six groups.
- The Excel download is **blocked** while any of these is open: an item has no pack size in litres (or 0), an item has no product group, or an area has figures but no matching block in the template. Set the area's block title to match the template (for example RATHNAPURA). The messages say which item or area.
- Where an item's purchase group differs from its template type, a warning is shown. Secondary follows the template.

## Screens

- Edits to matches, names, picks, titles, groups and bank labels stay on screen until saved or until you leave; showing another month does not wipe them. Save buttons send only what you changed.
- Download is disabled while the month or area on screen differs from the report shown; press Show first.

## Who can use it

- View and download: RD Collection needs the **Customers transactions** report permission. RD Sales and RD Sales Breakdown need the **Sales by items** report permission.
- Change settings (bank short names, item maps, area settings, bill-to-area picks, subcategory groups, template upload and reset): the **Preferences** edit permission.

## Templates: where they live, upload, reset

- Shipped copies sit in the server image: `.../RdReports/assets/outlet-wise-rd.xlsx` and `rd-sales-breakdown.xlsx`. Master copies for editing are in this repo: `resources/OUTLET WISE RD FORMAT.xlsx` and `resources/RD SALES BREAKDOWN TEMPLATE.xlsx`.
- **Replace template** uploads a new `.xlsx` (max 5 MB). The server checks it can be read as that template before saving it. The saved copy is stored per organization in the database and used from then on.
- **Use original template** (asks for confirmation) deletes the saved copy and goes back to the shipped one.
- If a saved template becomes unreadable, the report falls back to the shipped template.
- When you change the shipped templates, update both the `resources/` master and the server `assets/` copy, then redeploy the server (`deploy-fork.py --only server`).
