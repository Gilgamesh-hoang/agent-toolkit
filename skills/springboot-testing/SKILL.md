---
name: "springboot-testing"
description: "Write high-quality unit and integration tests for Java Spring Boot (JUnit 5, Mockito, AssertJ, slice tests, Testcontainers) with a spec-driven oracle so tests verify business correctness, not just technical robustness. Use when writing/reviewing tests, increasing coverage, or testing Spring Boot controllers/services/repositories. | Viết unit/integration test chất lượng cao cho Spring Boot, đối chiếu spec/nghiệp vụ; dùng khi cần viết/review test, kiểm thử, tăng coverage."
---

# Spring Boot Testing Skill

Goal: write tests that **catch real bugs AND prove the code does the right business thing** — not tests that merely turn coverage green. Two golden rules:
1. *Coverage is a floor, not a target. A line that is executed without a meaningful assertion is not tested.*
2. *The expected value (the oracle) must come from an independent source of truth — the business spec — never derived from the implementation. A test whose answer was read off the code only proves "the code does what the code does".*

## 0. Business correctness & spec-driven oracle (MANDATORY — do this first)

A test can pass, have no NPE, and hit every branch, yet still lock in code that is **wrong against the business requirement**. The whole point of a test is to compare behavior against an *independent* expectation. If the agent invents the expected value by reading or mentally running the implementation, the test is circular and gives false confidence.

**Where the oracle comes from:**
- The user provides the business context when invoking this skill: a ticket, PRD, acceptance criteria, API contract, worked examples, business rules, or a spec document. **Actively use it** — derive every expected value from the spec's concrete examples (e.g. "order ≥ 500k → free shipping", "3 items → 15% discount", "round half-up to 2 decimals"), not from the code.
- **If no business context was provided and the logic is business-meaningful** (pricing, tax, discounts, eligibility, state transitions, permissions, money, quotas, SLA), **STOP and ask the user for it** before asserting expected values. Do NOT guess an oracle from the implementation. If the user cannot provide a spec, state the assumptions you are making explicitly at the top of the test file and flag them for human review.

**How to write spec-driven tests:**
- Turn each acceptance criterion / business rule into at least one test, named in business language (given-when-then / "should…") that quotes the rule.
- Take concrete input→output pairs straight from the spec's examples and assert those exact numbers/states.
- Cover **business edge cases**, not just technical ones: rule boundaries (499k vs 500k), rounding and currency scale, tax/discount stacking order, valid vs invalid state-machine transitions, expiry/cutoff times, quota limits.
- For business invariants that must always hold, use **property-based testing** (jqwik): "total is never negative", "sum of split amounts equals the original", "applying then reversing an operation is a no-op".

**Traceability (report back to the user):**
- Produce a short map of **requirement → test(s)**.
- Flag any **acceptance criterion with no test** (gap) and any **code branch with no backing requirement** (possible over-implementation, dead rule, or missing spec).

**When code contradicts the spec:**
- Do NOT silently write a test that matches the (possibly wrong) code. **Report the discrepancy** and ask the user whether to fix the code or update the spec. Only then write the test against the agreed correct behavior.

**Label honestly — two different kinds of test:**
- **Specification test**: verified against the spec. This is what proves correctness.
- **Characterization test**: locks *current* behavior to make refactoring safe. Mark these clearly (e.g. `// CHARACTERIZATION: locks existing behavior, NOT verified against spec`) so nobody mistakes them for a correctness guarantee.

**Honest limit:** even done perfectly, this cannot *guarantee* business correctness — a human must ultimately confirm the oracle is right. What this skill guarantees is that assumptions and code-vs-spec conflicts are **surfaced for human review** instead of being silently baked into green tests.

## 1. Survey the project before writing anything (MANDATORY)

Before writing the first test, read: the build file (`pom.xml` / `build.gradle`), the `src/test` tree, and the test dependencies already present. **Follow the project's existing stack** (JUnit version, mocking library, Boot version) — evidence in the repo beats defaults. Only add a new test dependency (Testcontainers, AssertJ, jqwik, etc.) when the project lacks it and it is genuinely required.

Check the Spring Boot version to pick the right annotations:
- Boot 2.x / 3.0–3.3: use `@MockBean`, `@SpyBean`
- Boot 3.4+: use `@MockitoBean`, `@MockitoSpyBean` (`@MockBean` is deprecated)

## 2. Test layering strategy (test pyramid)

Match the test type to the logic under test. Wrong layer = either too slow (integration for pure logic) or too shallow (a unit test that mocks the DB away).

| Layer | Tools | Speed | Use for |
|-------|-------|-------|---------|
| **Unit** (most) | JUnit + Mockito, NO Spring context | milliseconds | Business logic, services, calculations, validation |
| **Slice** (some) | `@WebMvcTest`, `@DataJpaTest` | ~1–2s | Controller routing/JSON/validation; JPA queries |
| **Integration** (few) | `@SpringBootTest` + Testcontainers | ~10s | Real wiring, real DB, transactions, message brokers |
| **E2E** (very few) | Full stack + HTTP + security | slowest | Critical business flows end to end |

Aim for a **pyramid**: many unit tests, fewer slice/integration, very few E2E. Avoid the "ice-cream cone" (many E2E) — slow, flaky, and hard to localize failures.

Target: the whole unit suite finishes in under 10 seconds so developers run it locally, often.

## 3. AVOID MISSING BUGS — edge-case checklist for EVERY method

For every method/endpoint, write tests for:

- **Happy path**: valid input, correct result (expected value from the spec — see section 0).
- **Boundary values**: 0, -1, negatives, min/max, empty string `""`, single-character string, over the limit (`Integer.MAX_VALUE`, oversized lists).
- **Null / empty Optional**: null input, null fields, `Optional.empty()`, empty collection vs null.
- **Error paths**: exception thrown with the correct type *and* message; transaction rollback; validation failure (400); not found (404); unauthorized/forbidden (401/403).
- **Duplicate / conflict**: unique constraint, duplicate insert, optimistic locking.
- **State / ordering**: calling twice (idempotency), calling when state is not ready.
- **Sensitive data types**: `BigDecimal` (use `isEqualByComparingTo`, NOT `isEqualTo`, because 100 != 100.00), date/timezone, floating-point rounding, encoding/unicode.
- **Concurrency** (if there is shared state): race conditions that can actually occur.

Rule of thumb: if the code has `if / else / catch / switch / ?:`, every branch must have at least one test that goes through it WITH an assertion that checks that branch's outcome.

## 4. Unit tests (JUnit 5 + Mockito + AssertJ)

**JUnit 5:**
- `@ExtendWith(MockitoExtension.class)`; do NOT use the old JUnit 4 runner.
- Use `@ParameterizedTest` + `@CsvSource` / `@MethodSource` / `@ValueSource` for multiple inputs — each row is a separate test, and one failing row does not stop the others. This is the natural place to feed the spec's example table.
- `@Nested` to group; `@DisplayName` for readable reports.
- `@BeforeEach` for fresh state per test; tests must be independent and runnable in any order.
- No `Thread.sleep()` for async — use `Awaitility`.
- Do not test private methods directly — test them through the public API.

**Mockito — avoid fake tests (pass but verify nothing):**
- **Default to stubs; only `verify` when the call itself is the point of the test** (e.g. email sent, event published). Verifying every internal call is brittle and worthless.
- Do NOT mock the class under test. Mock its dependencies only.
- Do NOT mock external types you don't own (third-party libraries) — wrap them in an adapter interface and mock the adapter.
- Use `MockitoExtension` with strict stubbing to auto-detect unused stubs.
- Argument matchers: use matchers for ALL args or none — mixing raw values with matchers throws.
- Static mocks (`mockStatic`) and spies: only for hard boundaries (time, randomness, legacy code). Prefer extracting an injectable dependency instead.

**AssertJ — assertions with context:**
- Prefer AssertJ (`assertThat(...)`) over `assertEquals` — clearer failure messages, chainable: `.isNotEmpty().hasSize(3)`.
- Exceptions: use `assertThatThrownBy(...)` and check BOTH type AND message.
- `SoftAssertions` when you want all assertions to run and report every failure at once.
- `BigDecimal`: `isEqualByComparingTo()`.

## 5. Slice tests (fast, isolate bugs by layer)

Prefer slices over `@SpringBootTest` (a slice loads in ~1s vs 10s+):

- **Controller — `@WebMvcTest(XxxController.class)`**: test routing, JSON serialize/deserialize, `@Valid` validation, exception handling (`@ControllerAdvice`), status codes. Mock the service with `@MockitoBean`. Use `MockMvc` or `MockMvcTester` to assert the response.
- **Repository — `@DataJpaTest`**: test JPA queries, mappings, custom `@Query`. Defaults to embedded H2; BUT if you need to validate against the real DB, combine with Testcontainers + `@AutoConfigureTestDatabase(replace = NONE)`.
- Use `@Import` to load specific config beans into the slice; `application-test.yml` + `@ActiveProfiles("test")`.
- Keep mock declarations consistent across test classes so Spring reuses the context (faster suite).

## 6. Integration tests (Testcontainers — real DB)

**Why not H2 for integration:** H2 accepts SQL that MySQL/Postgres reject (reserved words, JSON operators, window functions) and does not reproduce real locking/dialect behavior → it **hides bugs**.

- Boot 3.1+: use `@ServiceConnection` to auto-wire the datasource from the container (no manual `@DynamicPropertySource`).
- Pin a specific image (`postgres:16.2`) for reproducibility across machines and CI.
- `withReuse(true)` + a `static` container for the whole class to save time (MySQL cold start ~10s).
- Data isolation: run each test inside a transaction that Spring rolls back, keeping the DB clean without manual cleanup.
- Docker must be available on the test/CI machine. For MyBatis-Plus, provide an explicit schema-init script.

## 7. Measuring test quality — coverage is a FLOOR, not a target

- Set a realistic minimum: ~80% on business logic; exclude DTOs, getters/setters, config, and the main class from JaCoCo.
- Do NOT chase 100%, and do NOT use coverage as a developer KPI → it breeds junk tests.
- A drop in coverage is a signal that new code is untested.
- **Mutation testing (PIT / pitest)** measures whether the tests catch *code* regressions: PIT mutates the code (flips conditions, swaps operators) and checks whether a test fails. A surviving mutant means the test is weak even at high coverage. Note: PIT measures strength against the code, NOT correctness against the spec — that is what section 0 is for. Use both.

## 8. Review checklist before declaring done

Business correctness (section 0):
- [ ] Do expected values come from the spec/requirement, not from the implementation?
- [ ] Does every acceptance criterion / business rule have a test?
- [ ] Is any code branch with no backing requirement flagged to the user?
- [ ] Are characterization tests clearly labeled as NOT verified against spec?
- [ ] Were any code-vs-spec discrepancies reported instead of silently encoded?

Technical robustness:
- [ ] Is there a test for each if/else/catch branch?
- [ ] Are there tests for null / empty / boundary?
- [ ] Is the class under test being mocked? (it must not be)
- [ ] Does every test carry a meaningful assertion, or is it "just for coverage"?
- [ ] Are there redundant (brittle) verifies?
- [ ] Do integration tests use a real DB (Testcontainers) instead of bug-hiding H2?
- [ ] Are tests independent, order-free, and sleep-free?
- [ ] Do test names describe BEHAVIOR (given-when-then / should...)?
- [ ] Are the annotations correct for the Boot version (`@MockitoBean` for 3.4+)?

## References

- github.com/zander-zyx/java-development-skill (testing/ directory)
- github.com/SoftwareOneHN/dev-kit (adversarial code review + testing)
- Spring Boot Testing docs, Testcontainers docs, PIT mutation testing, jqwik (property-based testing).