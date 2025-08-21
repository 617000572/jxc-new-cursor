/* generated using openapi-typescript-codegen -- do not edit */
/* istanbul ignore file */
/* tslint:disable */
/* eslint-disable */
export type SOCreate = {
    currency: string;
    counterparty: string;
    lines: Array<{
        sku_id: string;
        qty: number;
        price?: number;
        uom_id: string;
    }>;
};

