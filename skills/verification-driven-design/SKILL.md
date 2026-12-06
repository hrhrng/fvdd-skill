---
name: verification-driven-design
description: >-
  Language-agnostic methodology for Formal-Verification-Driven Design (FVDD / VGD / PDD).
  Use when designing an FVDD project/repository structure, auditing implicit state machines,
  or refactoring stateful, concurrent, distributed, storage, security, or policy-critical
  systems into verification-friendly architectures (Sans-I/O / Functional Core) backed by
  an orthogonal, risk-tiered verification matrix. 当用户要求设计 FVDD 项目结构与目录分层、
  穷举隐式状态机、重构为形式化验证友好代码、设计形式化验证体系或 CI 门禁时激活。
---

# 形式化验证驱动设计（Verification-Driven Design / FVDD）

通过架构约束、静态边界与自动化验证器，把关键不变量交由编译器与数学证明器守卫，而不是依赖人工 Code Review 碰运气。遵循两项纪律：
- **正交分层（Orthogonal Layering）**：每一层验证只瞄准其他层抓不到的独立故障类，**同一槽位不重复维护重叠工具**。
- **按风险分级（Risk-Tiered Assurance）**：普通逻辑用低成本自动化门禁；只有“一票否决”的核心（鉴权、隔离、GC、共识、资金/配额）才引入定理证明等重武器。

## 适用边界与裁剪原则（切忌教条照搬）

先按项目形态判断投入级别，**死守核心隔离原则，灵活裁剪目录与工具**：

- **强推荐全套**：云基础设施/沙箱控制面、存储引擎、分布式调度/共识、权限/安全网关、交易/账务等高危有状态系统。
- **只用轻量版**：常规后端业务服务（抽纯状态核 + 类型边界 + 属性测试即可，不必强上独立 `ports/`、TLA+ 或 Lean 4）。
- **不推荐强套**：早期快速试错的 MVP、一次性脚本、纯展示型 UI（需求频繁变动时过早形式化会拖慢迭代）。
- **老项目切忌硬改目录**：已有大型仓库无需推倒重命名成 `spec/core/ports/shell/verify`；只要在现有包结构内做到**纯核零 I/O 单向依赖 + 先落盘后副作用 + 不变量单一真源**，即为正宗 FVDD。

---

## 阶段一：业务对齐、隐式状态显性化与不变量台账

动手设计结构、建模或重构之前，先对齐业务语义、盘点隐式状态并建立 `spec/invariants.md` 台账：

1. **业务语言 ⇄ 领域模型双向翻译（无需业务方懂 DDD）**：
   - **正向提炼**：不要求业务方学 DDD 或形式化术语，只通过 4 个大白话问题——核心对象有哪些阶段（`State`）、谁能发起哪些动作（`Command` / `Capability`）、哪些底线绝对不能破（`Invariants`）、操作撞车或中途断网超时怎么收场（`Ambiguous` / Fallback）——把自然语言提炼为统一词典；服务端纯核、DB 约束与对外接口/前端共用同一套阶段名与命令语义。
   - **反向回译（Counterexample-to-Business）**：当穷举、仿真或模型检验暴露出未定义边界或规则冲突时，必须把机器反例翻译成具体业务场景故事请人类拍板，而非丢出内部字段日志；确认后再写回 `spec/invariants.md` 与 `core/fsm/`。
2. **清点隐式状态机与 4 大高危代码气味**：
   - **多布尔 + 可空句柄组合态**：靠 ≥2 个可变 `bool`/`AtomicBool` 或 `Option<Handle>` 隐式编码生命周期阶段（尤其警惕贴了 `#[allow(clippy::struct_excessive_bools)]` 压制警告的结构体）；
   - **不对称初始化/清理**：启动路径置位/占用了多项状态或资源句柄，但 `abort`、`Drop` 或 `?`/异常早退路径漏清；
   - **资源池/槽位复用残留**：可复用槽位归还池中时漏清安全/防火墙/围栏标志，导致跨租户泄漏；
   - **跨 `await` / I/O 放锁临界区与墙钟裁决**：修改状态或占槽位后跨异步挂起点未加 RAII 守卫，以及用物理墙钟（`SystemTime`）裁决租约或陈旧性。
   - **按 P0 / P1 / P2 分级治理（切忌把全仓 50+ 状态机全塞进纯核）**：**P0**（跨节点、落盘持久化、租户隔离/资金/配额账本）必须抽入纯核与形式化门禁；**P1**（单进程内存并发协议，崩溃可重建）留在原生代码配并发调度与取消安全测试；**P2**（单次请求/CLI 瞬态杂项）正常编码即可。
   - **控制面 FSM × 原生数据面**：OS 系统调用、存储压缩、零拷贝 I/O、GPU/SIMD 热路径留在 `shell/` 原生引擎内并封装为局部物理状态，仅将资源/块/页生命周期裁决抽进 `core/fsm/`，通过显式 `Effect` 与能力令牌对接。
3. **按 CALM 原则划分协调边界**：
   - **单调迁移**（半格 / Join-Semilattice：递增 epoch、fence token、墓碑标记、安全/隔离等级只升不降）→ 无需全局强协调即可安全合并/复制。
   - **非单调判定**（“已无引用可 GC”、“配额未超上限”、“唯一持有者”）→ 必须收口到单一原子协调点（单语句 CAS / 可串行化事务 / 单写者锁）。
4. **写死并编号四类显式不变量与跨模块合约**（统一记入 `spec/invariants.md`，每条保留“业务人话说明”与精确规约）：
   - **Safety（`INV-S*`）**：绝对不允许到达的非法状态。
   - **Liveness（`INV-L*`）**：在公平调度下必须最终收敛的状态（无死锁、无活锁、无永久僵尸资源泄漏）。
   - **Security / Hyperproperty（`INV-SEC*`）**：除单轨迹访问控制外，明确双轨迹非干扰（租户 B 的任意行为不得改变租户 A 的可观测输出/错误码/缓存行为）、密钥零外泄与隔离等级永不降级。
   - **Evolution / Upgrade（`INV-UPG*`）**：跨版本滚动升级与回滚兼容（`v1 -> v2` 迁移保持不变量、v1/v2 混跑读写不破契约）。
   - **Assume-Guarantee 合约**：多子系统交互时，为每个模块显式写明前置假设（`Assumes`）与后置保证（`Guarantees`），校验上游 `Guarantees ⇒ 下游 Assumes`，避免多状态机联合穷举爆炸或“互相以为对方已校验”的夹缝漏洞。

---

## 阶段二：设计 FVDD 项目结构（5 环拓扑 + Sans-I/O）

按**可验证性信任边界与确定性衰减环**组织仓库目录（完整目录模板、DDD→FVDD 渐进迁移、项目规模裁剪与反模式清单见 [references/project-structure.md](./references/project-structure.md)）：

```text
repo/
├── spec/       # [Ring 0] invariants.md 台账、protocol/ (TLA+/Quint)、proofs/ (Lean 4)
├── core/       # [Ring 1] 确定性纯核：types/ | codec/ | policy/ | fsm/<subsys>/
├── ports/      # [Ring 2] 极薄抽象端口契约（CAS 存储、时钟/随机注入、能力句柄接口）
├── shell/      # [Ring 3] 薄命令式外壳：runtime/ | storage/ | transport/ | os_adapter/
└── verify/     # [Ring 4] 独立 6 槽位验证套件（dev/test 依赖，不污染生产构建）
```

### 1. 依赖方向铁律（单向无环 DAG）
- `shell/ -> ports/ -> core/`（`core/` 内部：`fsm -> policy & codec -> types`）；`verify/` 独立位于测试顶层。
- **`core/` 零外部世界依赖**：通过构建依赖图 + Linter 静态禁止 `core/` 导入 `shell/`、异步运行时、网络、文件系统、数据库、系统时钟、随机数及遍历无序的哈希集合。
- **所有存储后端共用同一份 `core/fsm/`**：禁止在 `shell/storage/*` 各自写状态流转逻辑。

### 2. 确定性核心规范（`core/`）
每个 P0 有状态子系统在 `core/fsm/<domain>/<subsystem>/`（中大型仓库按领域分层，**禁止把十几个状态机平铺在 `core/fsm/` 根目录下**）固定拆为 **5 个同构文件**：`state`（仅放影响分支的极简可哈希离散字段）、`input`（命令/回执/离散超时与崩溃事件）、`effect`（声明式副作用清单，必带 `op_id`/`fence_token`）、`transition`（唯一纯函数 `step(state, input) -> Result<(next_state, effects[]), err>`）、`invariants`（可执行 `check_invariants(state)`，供穷举/仿真/生产三处复用）。
- **两阶段显式拆分**：把所有“放锁做 I/O 再重拿锁”拆为 `BeginOp -> Effect::DoIO -> CommitOp(epoch, outcome)`。
- **逻辑时钟与三态租约**：一切覆盖与陈旧裁决使用单调 Epoch / Lamport / HLC；租约判定遵循 TrueTime 区间语义分为三态 **`Valid | Expired | Uncertain(clock_skew)`**——**绝不依赖本地定时器保 Safety**（任何节点都可能因 GC/STW 停顿导致租约静默过期，必须由存储端单调 `fence_token` 兜底）。
- **边界加固**：`core/codec/` 坚持 **Parse, Don't Validate（LangSec）**（不可信字节一次性解析为规范 AST，禁止二次解析）；`core/types/` 用 **Capability / Taint**（`VerifiedTenantScope`、受限目录句柄、不可序列化 `Secret`）消灭隐式全局权限。
- **显式 FSM vs 轻量 Effect 编排边界**：需要落盘、滚动升级或 BFS 状态去重的核心实体用显式 5 文件 FSM（天然可 `Clone + Eq + Hash + Serialize`）；纯内存/长多步编排且仅跑确定性仿真的 Saga 可用生成器或轻量 `Effect` + 可插拔 Handler 减少手写状态拆分。

### 3. 薄外壳与 Port 契约（`shell/runtime/` + `ports/`）
1. **原子提交（Persist-Before-Effect）**：在单语句 CAS 或可串行化事务内读状态 → 调 `core/fsm::step()` → 将 `next_state` 与待执行 `effects`（Outbox）**一起原子落盘**；冲突则重试，绝不先执行外部 Effect 再落盘。
2. **锁外幂等执行**：提交后再异步执行已落盘的 `Effect`，携带幂等键与单调 `fence_token`。
3. **回执再入、保守分类与确定性 Fallback**：`Input::IoOutcome` 必须显式区分确定拒绝（`Rejected`）与结果未知（`Ambiguous`，超时/断连等未知异常一律 Fail-Closed 归为 `Ambiguous`）；只读操作遇 `Ambiguous` 可按固定顺序确定性 Fallback，有副作用写操作必须先经 `Fence / Idempotent-Replay / Reconcile` 状态收口后再切换或终止。崩溃或异步取消后扫描持久化 Outbox 自动恢复。

---

## 阶段三：搭建 6 槽位正交验证矩阵

按子系统风险等级选择所需槽位；**同一槽位内只选一套主工具，禁止堆砌重叠栈**。各语言具体工具映射与防重叠剪枝见 [references/tooling.md](./references/tooling.md)。

| 槽位 | 瞄准的故障类 | 语言无关的做法 | 启用级别 |
| :--- | :--- | :--- | :--- |
| **1. 静态与结构门禁** | 核内混入 I/O、隐式权限、二次解析走私、协议乱序 | 模块依赖边界 Lint、禁用 API 清单、能力令牌 / 污点 / 状态类型 | 必选（全仓核心） |
| **2. 状态机与协议穷举** | 可达非法状态、跨节点竞态、崩溃恢复故障、活性失效、只测快乐路径的空洞 Trace | 直接驱动真实 `core/fsm/` 的**代码级有界 BFS 穷举** + 跨进程/崩溃/活性全局协议模型检验（TLA+ / Quint）+ **Trace Validation 与故障/取消分支覆盖率门禁** | 必选（有状态/分布式） |
| **3. 单函数与解析器边界** | 算术溢出、panic、解析器绕过、畸形字节流 | **单一统一 Harness** 同时驱动属性测试（PBT）、覆盖率引导 Fuzzing 与有界符号/模型检验（专打 `core/codec` 与 `core/policy`） | 必选（所有边界解析与守卫） |
| **4. 无界数学证明** | 仅在无界规模（$N \ge 4$ 节点、任意深度 DAG、任意规则集）才暴露的漏洞 | 只选**一套**定理证明器（优先 **Lean 4**）：在 `spec/proofs/` 写极简可执行规约并做无界归纳证明，用 **DRT（差分随机测试）** 对齐生产代码（或直接从纯核提取验证） | 仅限一票否决核心 |
| **5. 并发、取消、掉电与双轨迹等价** | 线程内存序交错、异步半途取消泄漏、未 `fsync` 掉电损坏、多后端分叉、跨租户侧信道、滚动升级损坏 | 受控并发调度/内存模型检查 + **逐 `await` 挂起点强制取消（Cancel-Safety）** + 种子确定性仿真（DST + Swarm）+ 掉电乱序子集测试 + **差分神谕**（多后端互验；单 DB 项目也用 100 行内存参考 Port vs 真实 DB 组成 2 后端差分）+ **Hyperproperty 双轨迹自组合**（非干扰、休眠/优化等价）+ **v1↔v2 迁移/混跑测试** | 按子系统特征选用 |
| **6. 外壳现实与测试质量守门** | DB 隔离级异常（Write Skew）、真实 OS 沙箱逃逸、高覆盖“水测试”、生产静默损坏 | SQL 隔离级/CAS 异常测试 + **真实内核/OS 安全契约测试** + 核心守卫**变异测试（Mutation Testing）** + 生产期常开轻量 `invariant()` fail-fast 断言 | 必选（持久化/安全边界） |

---

## 阶段四：反空洞双验与 CEGIS 反例固化（强制步骤）

永远不要仅凭“绿灯”信任任何新规约、模型或测试，必须执行双验并沉淀反例：

1. **正向验证**：修复后的代码与模型全部通过不变量检查。
2. **负向复现（故障注入）**：故意破坏一条关键守卫（删掉围栏检查、放开越权校验、回退补丁或跑变异测试），确认验证器**必定失败并输出最小反例**。若故意破坏不变量后仍绿灯，说明规约或测试空洞（vacuous），必须先修神谕。
3. **CEGIS 反例永久固化**：凡验证器或线上事故产出的最小反例，一律固化进 `verify/counterexamples/` 作为不可删除的必跑回归资产，形成单调收敛硬约束，杜绝 AI 修复时“改好 B 又改坏 A”的打地鼠循环。

---

## 阶段五：锁死 CI 门禁与 PR 隐式状态雷达

- **PR 必过快门禁**：结构与依赖 Lint、纯核 BFS 状态图穷举、差分神谕、异步取消安全、快速属性/有界检查。
- **定时/夜间深门禁**：长时覆盖率引导 Fuzzing、高 seed 数量 DST Swarm 仿真、全量 TLA+/Lean 证明重跑、变异测试、真实 OS/内核逃逸契约测试。
- **PR 隐式状态雷达**：凡 PR 在 `core/` 新增杂乱布尔/可空阶段字段、墙钟比较，或在 `shell/` 新增多 `bool`/`Option<Handle>` 组合、不对称清理、跨 `await` 放锁与 `#[allow(clippy::struct_excessive_bools)]` 捂嘴标记，要求明确归档为 P0（进纯核与 `spec/invariants.md`）或 P1/P2（配对应契约测试）后才允许合入。

---

## 验收清单

完成一次 FVDD 架构设计、审计或重构前，逐项核对：
- [ ] 仓库结构满足 `spec / core / ports / shell / verify` 边界，且 `core/` 零 I/O/时钟/RNG 依赖已被静态 Lint 锁死。
- [ ] 每个有状态子系统均收口到 `core/fsm/<subsys>/` 的 5 文件结构，外壳遵循 Persist-Before-Effect（CAS + Outbox）协议。
- [ ] `spec/invariants.md` 中每条 Safety / Liveness / Security / Upgrade 不变量与跨模块 Assume-Guarantee 合约均映射到至少一道自动门禁，且同一槽位无工具重叠。
- [ ] 每条新规约、模型或门禁均通过“负向故障注入复现”双验，所有发现过的反例已固化进永久回归反例库。
- [ ] 薄壳到真实数据库/操作系统的假设（事务隔离、取消安全、掉电顺序、OS 隔离）均有显式契约测试验证。
