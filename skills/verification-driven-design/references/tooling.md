# 主流语言生态工具映射（按 6 槽位正交对齐）

本参考表用于在执行 `verification-driven-design` 时，将 6 个语言无关验证槽位映射到具体技术栈。**原则：每个槽位只选一套主工具，不重复养重叠工具链。**

| 语言 | 槽位 1（架构/静态 Lint） | 槽位 2（FSM/协议穷举） | 槽位 3（属性/Fuzz/符号） | 槽位 4（无界证明，仅核心） | 槽位 5（并发/取消/DST/等价） | 槽位 6（变异/外壳守门） |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Rust** | Crate 依赖图 + `clippy.toml`（禁用 API/类型） | `Stateright`（直驱纯核）+ TLA+/Quint | `Bolero`（统一驱动 `proptest` + `libFuzzer` + `Kani`） | **Lean 4**（Cedar VGD + DRT，或 `Charon + Aeneas` 直提纯核） | `Shuttle` / `Loom` / `Miri` + `madsim` / `turmoil` + 逐 `.await` drop 取消测试 | `cargo-mutants` + SQL CAS/Elle + 内核逃逸契约 |
| **Go** | `depguard` / `go-arch-lint` | 纯 FSM BFS + TLA+/Quint | `testing/fuzz` + `rapid` | **Lean 4**（VGD + DRT） | `go test -race` + `testing/synctest` + 确定性仿真 + context 取消穷举 | `gremlins` + SQL 隔离测试 |
| **TypeScript / JS** | ESLint `no-restricted-imports` / `dependency-cruiser` | 纯 Reducer BFS + TLA+/Quint | `fast-check` + `jazzer.js` | **Lean 4**（VGD + DRT） | 确定性调度器 + AbortSignal 取消测试 | `Stryker` + DB 契约测试 |
| **Python** | `import-linter` + `ruff` | 纯 FSM BFS + TLA+/Quint | `Hypothesis` + `Atheris` | **Lean 4**（VGD + DRT） | 确定性事件循环仿真 + `CancelledError` 注入测试 | `mutmut` + DB 契约测试 |
| **Java / JVM** | `ArchUnit` | 纯 FSM BFS + TLA+/Quint | `jqwik` + `Jazzer` + `JPF` | **Lean 4**（VGD + DRT） | `Lincheck`（线性一致性 + 线程交错）+ 确定性执行器 | `PITest` + DB 契约测试 |
| **C / C++** | `clang-tidy` / 构建可见性 | 纯 FSM BFS + TLA+/Quint | `libFuzzer` + `CBMC` + ASan/UBSan | **Lean 4**（VGD + DRT） | `TSan` + DST（FoundationDB 风格） | `Mull` + OS 契约测试 |

## 槽位防重叠剪枝速查

- **槽位 4（无界证明）**：选了 **Lean 4** 就不要在同一项目里再并行养 Dafny / Verus / Flux / Coq；若团队完全是纯 Rust 且需要深度验证带内存指针的底层数据结构，再用 Verus 替代 Lean 4，同样坚持“二选一”。
- **槽位 3（单函数与解析器）**：有界符号执行（Kani / CBMC）只打短路径安全守卫与算术边界；变长协议/文本/归档解析器直接交给覆盖率引导 Fuzzing（libFuzzer / AFL++），不要拿符号执行硬啃复杂解析器。
- **槽位 2（状态机 vs 全局协议）**：单模块状态机直接用代码级 BFS 跑真实纯核；TLA+ / Quint 只留给跨进程、崩溃恢复、网络分区与全局活性（Liveness）协议，避免重复建模同一份单机状态。

## 跨语言零侵入 FVDD 辅助小工具（可选）

若不想在每个仓库重复手写 Python 架构门禁、账本断链检查与 Trace 校验脚本，可按需搭配零侵入单二进制 CLI（如 [`ilvm`](https://github.com/hrhrng/ilvm)，不侵入生产代码与依赖图）：
- **台账门禁**：`ilvm ledger-check spec/invariants.md --root .`（查重复 ID、缺失反例与断链路径）；
- **隐式状态机雷达与纯核门禁**：`ilvm fsm-scan <dir> --core <pure_fsm_dir> --purity-check`（盘点显式状态枚举、抓多 `bool`/`Option` 写点与 `struct_excessive_bools` 压制、校验纯核零 I/O）；
- **运行时轨迹对账与故障覆盖率**：`ilvm trace-check` / `ilvm trace-coverage`（校验真实 JSONL 日志并阻断“只测快乐路径”的空洞 Trace）。
