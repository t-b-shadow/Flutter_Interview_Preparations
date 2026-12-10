# Deep Dive — REST, GraphQL, and gRPC

> **Goal:** Compare API paradigms from client and system requirements, understand their generated tooling/caching/error models, and defend a protocol choice with operational trade-offs rather than fashion.
>
> **Stability note:** REST, GraphQL, Protocol Buffers, and gRPC semantics are durable concepts; transport support, Flutter package maturity, code generators, and proxy behavior are version/platform dependent. Pin tooling versions and verify the deployment path (including browser/web builds if applicable) before committing to a protocol.

**Prerequisites:** [Networking foundations](../../07-networking-serialization-and-caching.md), [HTTP lifecycle and resilience](01-http-lifecycle-and-resilience.md), [Realtime communication](02-realtime-communication-and-sync.md), and [architecture and modularization](../../09-architecture-and-modularization.md).

## 1. First distinguish the layers

REST and GraphQL primarily describe API/resource or query interaction models. gRPC defines an RPC framework/protocol using service methods and usually Protocol Buffers for messages. They are not perfectly interchangeable labels for “JSON vs. binary.”

- **REST:** commonly uses HTTP methods/status codes and resource-oriented URLs, but a REST-ish service can have different levels of adherence to REST constraints.
- **GraphQL:** clients request a selection of fields through a schema. It commonly runs over HTTP, and subscription/event transport is a separate concern.
- **gRPC:** clients invoke typed service methods using generated stubs and Protobuf messages; common native deployments use HTTP/2. Web/browser clients may require gRPC-Web or a gateway/proxy with different feature support.

The endpoint style does not determine your app architecture. Repositories, validation, local persistence, retries, observability, and domain error mapping still matter with every protocol.

## 2. At-a-glance comparison

| Concern | REST | GraphQL | gRPC |
|---|---|---|---|
| Mental model | Resources and representations | Typed graph/schema; client selects fields | Typed service methods/messages |
| Typical wire representation | Often JSON over HTTP | Often JSON over HTTP | Protobuf over HTTP/2; deployment/client constraints apply |
| Request shape | Endpoint + method + query/body | Operation document + variables | Method call + typed request message |
| Response selection | Defined by endpoint | Client-selected fields within schema | Defined by RPC response message |
| Caching default | HTTP cache semantics can apply naturally for suitable requests | Requires operation/client/server policy; normalized cache is a client feature, not automatic | Usually application/RPC-layer policy; ordinary browser-style HTTP caching is less direct |
| Error model | HTTP status plus problem/body contract | HTTP/protocol errors plus per-operation GraphQL errors; partial data may coexist | Canonical gRPC status plus details/metadata |
| Streaming | Separate technologies such as SSE/WebSocket/chunked responses | Subscriptions need a supported transport and server implementation | Unary and streaming RPCs are available where client, proxy, and platform support them |
| Code generation | Optional; often generated DTO/client | Schema/operation-driven generation common | Protobuf service/message stubs are central to typical use |
| Best fit | Broad interoperability, resource APIs, cacheable reads, simpler service boundaries | Flexible client views across related data and teams with schema ownership | Typed service-to-service/mobile RPC contracts, efficient payloads, streaming where supported |
| Main risks | Over/under-fetching across endpoint design, endpoint proliferation | Query complexity/security, client cache normalization, partial errors, schema governance | Toolchain/proxy complexity, mobile/web compatibility, binary debugging, schema evolution discipline |

This is a decision aid, not a benchmark. Latency and payload size depend on schema shape, compression, connection reuse, query, server execution, payload size, and implementation. Measure representative operations before claiming one protocol is inherently faster.

## 3. REST: resource-oriented contracts

A resource API usually exposes stable endpoint contracts with HTTP semantics:

```http
GET /v1/users/u-42/orders?limit=20&cursor=eyJvZmZzZXQiOjIwfQ
Accept: application/json
Authorization: Bearer <access-token>
```

```json
{
  "items": [{"id": "o-7", "status": "shipped", "total": 49.95}],
  "nextCursor": "eyJvZmZzZXQiOjQwfQ"
}
```

REST strengths include broad tooling, transparent HTTP behavior, resource-level caching and conditional requests (when correctly configured), and straightforward debugging. Endpoint-specific responses can be simple to document and monitor. Weaknesses may include multiple round trips for a screen or endpoint payloads that return fields a particular UI does not need.

REST is often the pragmatic choice when:

- the API has resource-shaped operations and can evolve with clear endpoint versions;
- HTTP caching, CDN behavior, and standard observability are valuable;
- clients include mobile, web, partner, and third-party consumers;
- the domain does not need arbitrary client-driven graph traversal;
- the team wants fewer schema/query tooling layers.

REST is not automatically simple: define pagination, error shape, compatibility, idempotency, auth, and cache rules deliberately.

## 4. GraphQL: client-selected data over a schema

A GraphQL query asks for specific fields through a schema. For example, one screen can request the user and a page of orders in one operation:

```graphql
query AccountOrders($userId: ID!, $first: Int!, $after: String) {
  user(id: $userId) {
    id
    displayName
    orders(first: $first, after: $after) {
      edges {
        cursor
        node { id status total }
      }
      pageInfo { hasNextPage endCursor }
    }
  }
}
```

Variables are sent separately from the operation document. Generated operation types can reduce runtime shape mistakes and provide typed access to results, but generators must be part of a reproducible build/CI workflow.

### Benefits and costs

Benefits:

- clients select fields they use and can compose related data in one operation;
- schema introspection/tooling and operation types improve discoverability;
- one graph can serve clients with different screen/data needs without endpoint proliferation.

Costs:

- a single endpoint can hide expensive or deeply nested work;
- authorization must be enforced at the right fields/resources, not assumed from schema visibility;
- operations need complexity/depth/rate limits and observability by operation identity;
- partial results plus an `errors` collection require an explicit client policy;
- normalized cache identity, pagination merge, invalidation, optimistic updates, and account isolation require deliberate setup;
- persisted/allow-listed queries and schema evolution add release/tooling practices.

GraphQL does not eliminate over-fetching or make data loading free. A query may still trigger N+1 resolver work on the server, and a client may still issue many operations. Mobile clients must also consider offline behavior, operation persistence, and cache freshness.

### Partial data and errors

A GraphQL response can contain both `data` and `errors`. Do not treat every non-empty `errors` list as total failure without considering whether partial rendering is safe; equally, do not silently present incomplete critical data as complete. Map errors by operation/field and product meaning. Transport failures and GraphQL execution errors are different categories.

## 5. gRPC: typed remote procedure calls

A Protobuf service definition describes methods and request/response messages, from which clients and servers can generate code. A simplified contract might be:

```proto
syntax = "proto3";

service Catalog {
  rpc GetProduct(GetProductRequest) returns (Product);
  rpc WatchInventory(WatchInventoryRequest) returns (stream InventoryUpdate);
}

message GetProductRequest {
  string product_id = 1;
}

message Product {
  string id = 1;
  string name = 2;
  int64 price_minor_units = 3;
  string currency_code = 4;
}
```

This illustrates schema shape, not a complete Flutter build setup. A real project chooses generator/plugins and runtime libraries, pins versions, runs code generation in CI, and validates native, web, and platform build support.

### Strengths and costs

- Strong typed service/message contracts and generated stubs reduce handwritten wire mapping.
- Binary encoding can reduce payload overhead in some workloads, but must be measured end-to-end.
- Unary RPC is request/response; client/server/bidirectional streaming can fit realtime service flows where supported.
- HTTP/2, proxies, load balancers, gateways, TLS, and mobile network transitions affect deployment behavior.
- Web builds often need a compatible gRPC-Web path or REST/GraphQL gateway; feature parity (especially streaming) may differ.
- Binary payloads are less directly inspectable; add safe structured logs, tracing, and tooling.
- Protobuf field-number compatibility is critical; never reuse removed field numbers, and follow schema evolution rules.

gRPC can be a strong fit where backend and client teams own a typed RPC contract and the target platform/proxy path is proven. It can be unnecessary complexity for a small public CRUD API or a web/mobile product whose infrastructure already standardizes on REST.

## 6. Caching and freshness are separate from protocol

| Layer | REST | GraphQL | gRPC |
|---|---|---|---|
| Transport/cache | HTTP cache directives, validators, CDN for suitable requests | HTTP caching may be possible depending on request method/operation and server; many setups use POST | Usually client/service-level caching; transport-level HTTP caches may not understand application semantics |
| Client data cache | Repository/query cache keyed by resource/parameters | Often normalized by object identity plus operation/variables; library-specific | Usually explicit repository/query cache keyed by method/request identity |
| Mutation invalidation | Invalidate affected resource/query keys | Update normalized entities or invalidate/refetch affected operations | Invalidate affected method/query keys or push updates |

In all cases, define identity, freshness, stale behavior, account scope, mutation invalidation, persistence, and offline policy. A GraphQL normalized cache does not know every business invariant; a REST ETag does not solve local offline conflicts; gRPC's typed messages do not define freshness. Check [server-state and query caching](../state-management/05-server-state-and-query-caching.md) for cache policy concepts.

## 7. Pagination choices

- **REST:** page number/offset, cursor, or continuation token in query/response. Cursor pagination often tolerates inserts better, but only if the server defines stable ordering and cursor semantics.
- **GraphQL:** commonly cursor connections with edges and `pageInfo`; clients must merge pages by stable identity and scope them to operation variables.
- **gRPC:** request/response messages commonly include page size and page token; streaming is not automatically equivalent to a pageable snapshot.

For all three, specify stable sort keys, duplicate/overlap behavior, filter changes, refresh while loading another page, terminal conditions, and authorization. Do not infer next-page state from a short page unless the server contract says that is valid.

## 8. Error and retry mapping

| Protocol | Typical failure layers | Client responsibility |
|---|---|---|
| REST | Transport + HTTP status + endpoint body/schema | Map status and body contract; retry based on method/idempotency and server guidance |
| GraphQL | Transport/HTTP + GraphQL parse/validation/execution errors; sometimes partial `data` | Separate transport from operation/field errors; decide whether partial data is renderable; avoid retrying deterministic query errors |
| gRPC | Connection/deadline + canonical RPC status + optional details/metadata | Map status to domain outcome; use deadlines; retry only statuses and operations allowed by service policy |

A protocol's status/error type does not determine whether the user should see an error, whether stale data remains visible, or whether a retry is safe. Use an application-level error model and follow the same idempotency, timeout, cancellation, and observability principles described in the [HTTP resilience lab](01-http-lifecycle-and-resilience.md).

## 9. Security and operational considerations

- Authenticate every request/connection and authorize each requested resource/operation; client-side hiding is not access control.
- GraphQL: constrain query depth/complexity, batch size, persisted operations, and expensive resolver fan-out. Avoid exposing unrestricted introspection if deployment policy disallows it.
- gRPC: protect service methods with authn/authz, deadlines and message-size limits; do not put secrets in metadata that can leak into telemetry.
- REST: validate input, use appropriate HTTP security/cache headers, and avoid putting credentials in URLs.
- All: use TLS, rotate credentials safely, apply rate limits, redact telemetry, and validate deep links/notifications before loading referenced resources.
- Observability should identify operation templates/names and latency/failure classes without logging sensitive payloads.

## 10. Selection strategy: a practical algorithm

Use a short decision process instead of selecting by trend:

1. **List clients and deployment constraints:** Flutter mobile only, web, desktop, third-party clients, gateways, proxies, and existing backend standards.
2. **Characterize operations:** resource CRUD, graph-shaped screen queries, command RPC, streaming, bulk, and file transfer.
3. **Set non-functional requirements:** latency, payload, offline/cache behavior, reliability, observability, security, and backward compatibility.
4. **Check team/ecosystem maturity:** schema ownership, code generation, tooling, testing, debugging, and on-call ability.
5. **Prototype representative hard cases:** auth renewal, pagination, partial failure, reconnect/stream, large payload, and web compatibility.
6. **Choose the simplest protocol that satisfies constraints:** document what it makes easier and what complexity it moves elsewhere.
7. **Reassess with measurements:** representative payloads, p95 latency, request count, failure recovery, build size, and developer workflow.

A hybrid is valid when boundaries are explicit—for example, REST for public resource APIs, gRPC between controlled services, or GraphQL as a client-facing aggregation layer. Avoid using multiple protocols without a clear ownership/operational benefit.

## 11. Testing and code generation workflow

- Keep schema/operation/proto source files reviewed and version-controlled.
- Pin generator/runtime versions; make generation reproducible and fail CI when checked-in output is stale if generated code is committed.
- Test parsing and unknown/optional fields, error mapping, pagination merging, and backward compatibility with fixtures.
- Use contract tests between client and server; mocks alone can drift from the deployed schema.
- For GraphQL, test operation documents, variables, partial data/errors, pagination, and normalized-cache invalidation.
- For gRPC, test generated client boundaries, deadline/status mapping, metadata, and streaming cancellation where supported.
- For REST, test status/error body variations, validators, retry/idempotency, and contract version skew.
- Maintain at least one integration path against a representative server/gateway. A fake transport cannot validate proxy, TLS, codegen, or platform streaming constraints.

## 12. Interview questions with model answers

### Q1. Is GraphQL a replacement for REST?

**Answer:** Not categorically. GraphQL lets a client select fields through a schema and can reduce round trips or endpoint-specific payload mismatch. REST remains excellent for resource APIs, standard HTTP caching, interoperability, and simpler contracts. The choice depends on clients, data shape, server governance, cache/security requirements, and team maturity.

### Q2. Does GraphQL solve over-fetching?

**Answer:** It can reduce fields returned for a particular query, but does not solve resolver N+1 work, expensive nested queries, too many operations, or cache invalidation. I use complexity controls, operation observability, batching/server data loading, and explicit client cache policy.

### Q3. Why choose gRPC for a Flutter app?

**Answer:** It can provide generated typed service contracts, efficient messages, and streaming where the client/platform/proxy support the required mode. I first validate Flutter package maturity, native/web compatibility, gateway infrastructure, debugging and observability. If the app needs a simple public CRUD API, REST may have lower operational cost.

### Q4. Is Protobuf binary encoding always faster?

**Answer:** No. It may reduce payload size or parsing costs in some cases, but connection setup, server work, compression, payload structure, gateway hops, and code/runtime overhead also matter. I benchmark representative end-to-end operations on target devices.

### Q5. How does caching differ in GraphQL?

**Answer:** GraphQL clients often normalize entities and merge operation results, whereas REST may leverage resource URLs and HTTP validators. Neither gives correct product freshness automatically. I define identity, invalidation, account isolation, and offline behavior explicitly and test mutation interactions.

### Q6. How do you handle partial GraphQL data?

**Answer:** I separate transport failure from execution/field errors and decide by feature whether partial results are safe to show. Non-critical sections may render while a failed section has a local error; critical consistency flows may fail the whole operation. The policy is explicit rather than treating any `errors` array as all-or-nothing.

### Q7. What should drive protocol choice at a senior level?

**Answer:** Client/platform constraints, data shape, latency and delivery requirements, cache/security semantics, compatibility, operational tooling, and team ownership. I prototype risky cases and measure; then I document trade-offs and migration boundaries rather than choosing a protocol by trend.

## 13. Exercises

1. Design the same profile-and-orders screen as REST endpoints and a GraphQL operation. Compare request count, cache identity, partial failure, and server authorization.
2. Define a Protobuf message evolution from version 1 to version 2. Identify safe additions and fields that must never be reused.
3. Choose among REST, GraphQL, and gRPC for a partner API, internal mobile dashboard, realtime collaboration client, and cross-platform Flutter product. State assumptions explicitly.
4. Create a failure mapping table for HTTP status/body errors, GraphQL partial errors, and gRPC status/deadline failures; map each into one application-level model.
5. Specify CI steps for operation/schema/proto generation and contract validation without relying on developers to remember a manual command.
6. Prototype one paginated screen with the protocol a team currently uses. Measure request count, p95 latency, payload, and stale/error behavior.

## Readiness checklist

- [ ] I can distinguish REST, GraphQL, and gRPC without reducing them to JSON versus binary.
- [ ] I can explain each protocol's cache and pagination implications.
- [ ] I understand GraphQL partial errors and query complexity risks.
- [ ] I understand Protobuf compatibility, gRPC status/deadline, streaming, and platform/proxy limits.
- [ ] I select based on requirements, target clients, team operations, and measured prototypes.
- [ ] I can design reproducible code generation and contract tests.
- [ ] I can describe when plain REST is the better senior engineering choice.

## References

- [GraphQL specification](https://spec.graphql.org/)
- [GraphQL documentation](https://graphql.org/learn/)
- [gRPC documentation](https://grpc.io/docs/)
- [Protocol Buffers language guide](https://protobuf.dev/programming-guides/proto3/)
- [Protocol Buffers best practices](https://protobuf.dev/best-practices/dos-donts/)
- [HTTP Semantics (RFC 9110)](https://www.rfc-editor.org/rfc/rfc9110)
- [Flutter networking cookbook](https://docs.flutter.dev/cookbook/networking)

## Related material

- [Networking deep-dive series](README.md)
- [HTTP lifecycle and resilience](01-http-lifecycle-and-resilience.md)
- [Realtime communication and synchronization](02-realtime-communication-and-sync.md)
- [Networking, serialization, and caching](../../07-networking-serialization-and-caching.md)
- [Server state and query caching](../state-management/05-server-state-and-query-caching.md)
- [Architecture and modularization](../../09-architecture-and-modularization.md)
