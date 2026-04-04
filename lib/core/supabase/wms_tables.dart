class WmsTables {
  static const documents = 'wms_documents';
  static const balances = 'wms_balances';
  static const ledger = 'wms_ledger';

  static const skus = 'wms_skus';
  static const locations = 'wms_locations';
  static const lots = 'wms_lots';
  static const uoms = 'wms_uoms';

  static const audit = 'wms_audit_log';
  static const attachments = 'wms_attachments';

  static const pickTasks = 'wms_pick_tasks';
  static const putawayTasks = 'wms_putaway_tasks';

  // Phase 11: Billing
  static const billingImports = 'wms_billing_imports';
  static const billingLines = 'wms_billing_lines';


  // Phase 14: AI Invoice
  static const invoices = 'wms_invoices';
  static const invoiceItems = 'wms_invoice_items';
  static const invoiceDocLinks = 'wms_invoice_doc_links';

  // Phase 12: Transport (TMS)
  static const transportTrips = 'wms_transport_trips';
  static const transportTripDocs = 'wms_transport_trip_docs';
  static const transportVehicles = 'wms_transport_vehicles';
  static const transportDrivers = 'wms_transport_drivers';
}
