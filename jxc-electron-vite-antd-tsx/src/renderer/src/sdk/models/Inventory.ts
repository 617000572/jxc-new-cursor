/* generated using openapi-typescript-codegen -- do not edit */
/* istanbul ignore file */
/* tslint:disable */
/* eslint-disable */
export type Inventory = {
    warehouse_id?: string;
    bin_id?: string;
    sku_id?: string;
    sku_code?: string | null;
    sku_name?: string | null;
    brand?: string | null;
    category?: string | null;
    uom_code?: string | null;
    batch_id?: string | null;
    lpn?: string | null;
    qty_physical?: number;
    qty_reserved?: number;
    quality_status?: Inventory.quality_status;
};
export namespace Inventory {
    export enum quality_status {
        PENDING = 'pending',
        QUALIFIED = 'qualified',
        REJECTED = 'rejected',
        FROZEN = 'frozen',
    }
}

