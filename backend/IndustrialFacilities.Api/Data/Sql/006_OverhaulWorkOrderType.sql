ALTER TABLE "WorkOrders"
    DROP CONSTRAINT "CK_WorkOrders_Type";

ALTER TABLE "WorkOrders"
    ADD CONSTRAINT "CK_WorkOrders_Type"
    CHECK ("WorkOrderType" IN ('Corrective', 'Preventive', 'Inspection', 'Emergency', 'Overhaul'));
