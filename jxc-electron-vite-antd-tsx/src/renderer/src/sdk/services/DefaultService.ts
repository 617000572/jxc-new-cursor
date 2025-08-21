/* generated using openapi-typescript-codegen -- do not edit */
/* istanbul ignore file */
/* tslint:disable */
/* eslint-disable */
import type { DNCreate } from '../models/DNCreate';
import type { InventoryList } from '../models/InventoryList';
import type { Ok } from '../models/Ok';
import type { PostingCreate } from '../models/PostingCreate';
import type { RMACreate } from '../models/RMACreate';
import type { SDGenerate } from '../models/SDGenerate';
import type { SOCreate } from '../models/SOCreate';
import type { WTCreate } from '../models/WTCreate';
import type { CancelablePromise } from '../core/CancelablePromise';
import type { BaseHttpRequest } from '../core/BaseHttpRequest';
export class DefaultService {
    constructor(public readonly httpRequest: BaseHttpRequest) {}
    /**
     * 最小登录
     * @returns Ok 登录成功
     * @throws ApiError
     */
    public postV1Login({
        requestBody,
    }: {
        requestBody: {
            username?: string;
            password?: string;
        },
    }): CancelablePromise<Ok> {
        return this.httpRequest.request({
            method: 'POST',
            url: '/v1/login',
            body: requestBody,
            mediaType: 'application/json',
            errors: {
                400: `参数错误`,
                401: `认证失败`,
            },
        });
    }
    /**
     * 健康检查
     * @returns any OK
     * @throws ApiError
     */
    public getHealthz(): CancelablePromise<{
        status?: string;
    }> {
        return this.httpRequest.request({
            method: 'GET',
            url: '/healthz',
        });
    }
    /**
     * 查询库存（分页）
     * @returns InventoryList 列表
     * @throws ApiError
     */
    public getV1Inventory({
        skuId,
        warehouseId,
    }: {
        skuId?: string,
        warehouseId?: string,
    }): CancelablePromise<InventoryList> {
        return this.httpRequest.request({
            method: 'GET',
            url: '/v1/inventory',
            query: {
                'sku_id': skuId,
                'warehouse_id': warehouseId,
            },
        });
    }
    /**
     * 创建销售订单
     * @returns Ok 创建成功
     * @throws ApiError
     */
    public postV1So({
        requestBody,
    }: {
        requestBody: SOCreate,
    }): CancelablePromise<Ok> {
        return this.httpRequest.request({
            method: 'POST',
            url: '/v1/so',
            body: requestBody,
            mediaType: 'application/json',
            errors: {
                400: `参数不合法`,
                409: `幂等等冲突（Idempotency-Key 重复）`,
                500: `服务内部错误`,
            },
        });
    }
    /**
     * 基于 SO 生成 SD（按策略拆分）
     * @returns Ok 已生成 SD
     * @throws ApiError
     */
    public postV1Sd({
        requestBody,
    }: {
        requestBody: SDGenerate,
    }): CancelablePromise<Ok> {
        return this.httpRequest.request({
            method: 'POST',
            url: '/v1/sd',
            body: requestBody,
            mediaType: 'application/json',
            errors: {
                400: `参数不合法`,
                409: `幂等等冲突（Idempotency-Key 重复）`,
                500: `服务内部错误`,
            },
        });
    }
    /**
     * 下发 WT（从 SD 生成仓库任务）
     * @returns Ok 已创建 WT
     * @throws ApiError
     */
    public postV1Wt({
        requestBody,
    }: {
        requestBody: WTCreate,
    }): CancelablePromise<Ok> {
        return this.httpRequest.request({
            method: 'POST',
            url: '/v1/wt',
            body: requestBody,
            mediaType: 'application/json',
            errors: {
                400: `参数不合法`,
                409: `幂等等冲突（Idempotency-Key 重复）`,
                500: `服务内部错误`,
            },
        });
    }
    /**
     * 复核台扫码生成 DN（事务内插入并扣减库存）
     * @returns Ok 已创建 DN
     * @throws ApiError
     */
    public postV1Dn({
        requestBody,
    }: {
        requestBody: DNCreate,
    }): CancelablePromise<Ok> {
        return this.httpRequest.request({
            method: 'POST',
            url: '/v1/dn',
            body: requestBody,
            mediaType: 'application/json',
            errors: {
                400: `参数不合法`,
                409: `幂等等冲突（Idempotency-Key 重复）`,
                500: `服务内部错误`,
            },
        });
    }
    /**
     * 对 DN 执行过账（应收/收入确认）
     * @returns Ok 已过账
     * @throws ApiError
     */
    public postV1Postings({
        requestBody,
    }: {
        requestBody: PostingCreate,
    }): CancelablePromise<Ok> {
        return this.httpRequest.request({
            method: 'POST',
            url: '/v1/postings',
            body: requestBody,
            mediaType: 'application/json',
            errors: {
                400: `参数不合法`,
                409: `并发/幂等等冲突`,
                500: `服务内部错误`,
            },
        });
    }
    /**
     * 创建 RMA（退/换/修）
     * @returns Ok 已创建 RMA
     * @throws ApiError
     */
    public postV1Rma({
        requestBody,
    }: {
        requestBody: RMACreate,
    }): CancelablePromise<Ok> {
        return this.httpRequest.request({
            method: 'POST',
            url: '/v1/rma',
            body: requestBody,
            mediaType: 'application/json',
            errors: {
                400: `参数不合法`,
                409: `幂等等冲突（Idempotency-Key 重复）`,
                500: `服务内部错误`,
            },
        });
    }
}
