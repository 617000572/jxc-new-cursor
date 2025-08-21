/* generated using openapi-typescript-codegen -- do not edit */
/* istanbul ignore file */
/* tslint:disable */
/* eslint-disable */
export type RMACreate = {
    dn_id: string;
    type: RMACreate.type;
    lines: Array<{
        dn_line_id: string;
        qty: number;
    }>;
};
export namespace RMACreate {
    export enum type {
        RETURN = 'return',
        REPLACE = 'replace',
        REPAIR = 'repair',
    }
}

