# The API family contract test (phase 032): the same file for all five languages. Run against a running stack:
#   scripts/contract.sh http://127.0.0.1:PORT
# The seed names come from the first migration (apple, banana, cherry).

# ping: no database; the request id is echoed back
GET {{base}}/api/v1/ping
X-Request-ID: contract-ping-1
HTTP 200
[Asserts]
header "Content-Type" contains "application/json"
header "X-Request-ID" == "contract-ping-1"
jsonpath "$.message" == "pong"
jsonpath "$.service" isString
jsonpath "$.version" isString
jsonpath "$.env" matches /^(local|localsim|ci|stg|prod)$/

# items: from the database, oldest first; a request id is generated when none is sent
GET {{base}}/api/v1/items
HTTP 200
[Asserts]
header "X-Request-ID" exists
jsonpath "$.count" >= 3
jsonpath "$.items[0].id" isInteger
jsonpath "$.items[0].name" == "apple"
jsonpath "$.items[1].name" == "banana"
jsonpath "$.items[2].name" == "cherry"
jsonpath "$.items[0].created_at" isString

GET {{base}}/api/v1/items?limit=2
HTTP 200
[Asserts]
jsonpath "$.count" == 2
jsonpath "$.items" count == 2

# validation: problem details with status 422
GET {{base}}/api/v1/items?limit=0
HTTP 422
[Asserts]
header "Content-Type" contains "application/problem+json"
jsonpath "$.status" == 422
jsonpath "$.title" isString
jsonpath "$.type" isString

GET {{base}}/api/v1/items?limit=101
HTTP 422
[Asserts]
header "Content-Type" contains "application/problem+json"

GET {{base}}/api/v1/items?limit=abc
HTTP 422
[Asserts]
header "Content-Type" contains "application/problem+json"
jsonpath "$.status" == 422

# unknown path: problem details with status 404
GET {{base}}/api/v1/does-not-exist
HTTP 404
[Asserts]
header "Content-Type" contains "application/problem+json"
jsonpath "$.status" == 404

# health
GET {{base}}/healthz
HTTP 200
[Asserts]
jsonpath "$.status" == "ok"

GET {{base}}/readyz
HTTP 200
[Asserts]
jsonpath "$.status" == "ready"
