# FVDD 项目结构设计指南（语言无关）

传统 DDD / 分层架构按**业务名词与技术分层**（`domain / application / infra`）组织目录；FVDD 按**可验证性信任边界与确定性衰减环（Verification Rings）**组织整个仓库，使每一层都能被对应的验证器零摩擦接管。

---

## 一、标准 5 环目录拓扑

```text
repo/
├── spec/                           # [Ring 0] 权威不变量台账、全局协议与无界证明
│   ├── invariants.md               # 编号不变量台账（INV-S* Safety / INV-L* Liveness / INV-SEC* Security）
│   ├── protocol/                   # 跨进程/分布式/崩溃恢复协议模型（TLA+ / Quint）与 Trace 映射
│   └── proofs/                     # 仅限一票否决核心的无界定理证明（如 Lean 4 参考模型与定理）
│
├── core/                           # [Ring 1] 确定性纯函数核（零 I/O、零时钟、零 RNG、零无序集合）
│   ├── types/                      # 强类型安全原语：Capability Token、污点/密级类型、单调格、逻辑时钟
│   ├── codec/                      # LangSec 边界解析器（Parse, Don't Validate）：不可信字节 -> 规范 AST
│   ├── policy/                     # 纯决策函数（鉴权、配额、隔离升级、路由）——无状态，最适合无界证明
│   └── fsm/                        # 显式状态机（仅收口 P0 核心；中大型项目按领域分层，严禁平铺数十个文件）
│       └── <domain>/<subsystem>/   # 如 control/sandbox/、storage/upload_queue/、node/slot_pool/
│           ├── state.*             # 极简可哈希状态（仅放影响分支的离散字段）
│           ├── input.*             # 外部命令 + I/O 回执 + 离散超时/崩溃事件
│           ├── effect.*            # 声明式副作用指令（只描述“做什么”，绝不执行）
│           ├── transition.*        # 唯一权威 step(state, input) -> Result<(state, effects[]), err>
│           └── invariants.*        # 可执行 check_invariants(state)（穷举、仿真、生产三处复用）
│
├── ports/                          # [Ring 2] 极薄抽象端口契约（依赖倒置接口）
│   ├── storage.*                   # 原子持久化原语（强调 CAS / 条件更新语义，而非裸 CRUD）
│   ├── clock_rng.*                 # 外壳所需时间/随机来源的显式注入接口
│   └── os_capability.*             # 受限目录句柄、受限网络客户端、沙箱运行时等能力接口
│
├── shell/                          # [Ring 3] 薄命令式外壳（所有 I/O、异步、并发、FFI/unsafe 的收口层）
│   ├── runtime/                    # 编排循环（读状态 -> 调 core/fsm -> 原子落盘 -> 异步执行 Effect）
│   ├── storage/                    # 各存储后端适配器（Memory / SQLite / PG / LSM 等，全部复用同一 core/fsm）
│   ├── transport/                  # HTTP / RPC / Mux 入口：必须先经 core/codec 解析为规范 AST
│   └── os_adapter/                 # 真实 OS / 内核 / FFI 边界适配（唯一允许低层系统调用的目录）
│
├── verify/                         # [Ring 4] 独立验证套件（按 6 槽位组织，不污染生产构建依赖）
│   ├── lint/                       # 槽位 1：模块依赖图规则、禁用 API 清单、PR 隐式状态雷达脚本
│   ├── state_explore/              # 槽位 2：直接驱动 core/fsm 的有界 BFS 穷举 + Trace Validation 适配
│   ├── fuzz_sym/                   # 槽位 3：统一 Harness（PBT + 覆盖率 Fuzz + 有界符号执行）
│   ├── drt_proof/                  # 槽位 4：spec/proofs 与 core/policy 的差分随机测试（DRT）桥接
│   ├── sim_concurrency/            # 槽位 5：DST+Swarm、并发调度、Cancel-Safety、CrashFs、差分神谕、Hyperproperty、升级混跑
│   ├── contracts_mutants/          # 槽位 6：DB 隔离级/CAS、Port 契约集、OS 逃逸红队契约、变异测试与反空洞负例
│   └── counterexamples/            # CEGIS 永久回归反例库（历史验证器/线上反例不可删除，防改 B 坏 A）
│
└── docs/adr/                       # 架构与不变量变更决策记录
```

---

## 二、依赖方向铁律（单向无环 DAG）

```text
spec/  <═══(规约对齐 / DRT / Trace，不编入生产产物)═══  verify/
                                                         │ (dev/test 依赖)
                                                         ▼
shell/  ───▶  ports/  ───▶  core/  (内部顺序: fsm ──▶ policy & codec ──▶ types)
```

必须用构建系统或架构 Lint 静态锁死以下 4 条边界：

1. **`core/` 零外部世界依赖**：禁止导入 `shell/`、异步运行时、数据库驱动、HTTP/RPC 客户端、文件/网络标准库、系统时钟、随机数与无序哈希表。
2. **`core/` 内部严格分层**：`types` 最低层，`codec` 与 `policy` 不依赖 `fsm`，确保边界解析器可单独高频 Fuzz、决策引擎可单独做无界证明。
3. **禁止在 `shell/storage/*` 里写业务状态判断**：多后端适配器只做“读快照 → 调 `core/fsm::step()` → 原子写回”，从结构上消灭多存储后端语义分叉。
4. **`verify/` 严格隔离为测试期依赖**：仿真器、穷举器、模糊测试引擎绝不进入生产二进制/部署包。

---

## 三、`core/fsm/<subsystem>/` 的 5 文件解剖

每个有状态子系统统一按这 5 个文件组织，保证结构与形式化模型 1:1 同构：

| 文件 | 必须放什么 | 绝对禁止放什么 |
| :--- | :--- | :--- |
| `state.*` | 仅放影响分支裁决的离散字段（阶段枚举、逻辑 Epoch / Fence、有序 Map/Set、归属者 ID） | 原始时间戳、日志缓冲、指标计数、错误文案、连接句柄、锁、无序哈希表 |
| `input.*` | 不可变离散输入：`Command`（外部意图）、`IoOutcome(op_id, result)`（副作用回执）、`FaultOrTimer`（租约过期/崩溃/重启） | 回调函数、闭包、可变共享引用、I/O 流对象 |
| `effect.*` | 声明式副作用数据（“发哪条消息 / 启动什么任务 / 写入哪条外部记录”，必带单调 `op_id` / `fence_token`） | 直接执行 I/O 的方法或带环境引用的 Future/Promise |
| `transition.*` | 唯一纯函数入口 `step(state, input) -> Result<(next_state, effects[]), err>`；跨 I/O 流程拆成 `BeginX -> Effect::DoX -> CommitX(epoch, outcome)` | 任何直接 I/O、时钟读取、随机数、静默吞错或隐式降级 |
| `invariants.*` | 可执行纯函数 `check_invariants(state)`，每条断言绑定 `spec/invariants.md` 的编号（如 `INV-S1`） | 仅在单元测试里才存在的私有拷贝（必须让 BFS、DST 和生产关键路径复用同一份定义） |

**选型边界（显式 FSM vs 轻量 Effect 编排）**：凡需要持久化落盘、跨版本滚动升级或做 BFS 状态哈希去重的核心实体，统一用上述显式 5 文件 FSM（天然可 `Clone + Eq + Hash + Serialize`）；仅用于纯内存多步编排且主要靠 DST 确定性仿真验证的 Saga/Workflow，可用语言自带生成器或无运行时依赖的轻量 `Effect` + 可插拔 Handler 减少手写状态拆分。

---

## 四、薄外壳的 3 步标准执行协议（Persist-Before-Effect）

纯核不碰 I/O，外壳怎么执行 `step()` 才能不在崩溃、并发或异步取消时撕裂状态？在 `shell/runtime/` 统一执行 **Outbox + CAS 3 步循环**：

1. **原子提交（Persist-Before-Effect）**：
   - 在单语句 CAS（`WHERE version = expected_ver`）或可串行化事务内：读取 `state` → 调用 `core/fsm::step(state, input)` → 将 `next_state` 与待执行 `effects`（Pending Outbox）**一起原子落盘**。
   - 若版本冲突，丢弃内存结果并重读重试；**绝不在持久化成功前先执行外部 Effect**。
2. **锁外幂等执行（Idempotent Effect Execution）**：
   - 事务提交后再异步执行已落盘的 `Effect`，所有外部请求必须携带 `op_id`（幂等键）与单调 `fence_token`（防过期旧请求覆盖新状态）。
3. **回执再入与崩溃恢复（Outcome Re-entry）**：
   - 副作用完成、失败或超时后，把结果包装成 `Input::IoOutcome(op_id, outcome)` 再次送入第 1 步；
   - 若进程崩溃或异步任务在 `.await` 被取消（Drop），重启/巡检器扫描持久化的 `Pending Outbox` 自动重试或触发 `Input::OpTimedOut`，天然满足崩溃一致性与 Cancel-Safety。

---

## 五、多 Provider / Port 契约与确定性 Fallback

FVDD 天然适配多 Provider / 多 Port 架构（多存储、多运行时、多云/多模型）：多个适配器共用同一份 `core/fsm`，且天然构成免费的多后端差分神谕（**即使生产只用单一数据库，也强烈建议配一个 ~100 行纯内存 `HashMap` 参考 Port 与真实 DB 组成“2 后端差分神谕”**）。为避免 `ports/` 沦为“抹平差异的最低公分母抽象”，必须守住 3 条契约：

1. **按决策语义分级 `IoOutcome`（未知一律 Fail-Closed 判 `Ambiguous`）**：
   - Port 不得把所有错误吞成笼统的 `Err`，至少区分 5 类决策语义：`Succeeded`、`Conflict`（CAS/版本冲突）、`RetryableNotApplied`（确认未触达远端）、`Ambiguous`（超时/断连/502/504/未知异常——远端**可能已生效**）、`PermanentRejected`（远端明确拒绝且未生效）。
   - 凡无法 100% 证明请求未产生副作用的异常，**保守归类为 `Ambiguous`**。
2. **把确定性 Fallback 写进 `core/fsm`，按副作用分两条轨道**：
   - **只读 / 无副作用操作**：遇 `Ambiguous` 按固定顺序确定性切换下一个 Provider（`A -> B -> Fail`）。
   - **有副作用写 / 创建操作**：严禁在 `Ambiguous` 后直接切 Provider B；必须先进入确定性收口状态——**可围栏场景**先发 `Effect::Fence(A)` 递增 `fence_token`/吊销旧租约再切 B；**同端场景**带同一 `op_id` 幂等重放或发 `Effect::Query(op_id)` 查明状态后再推进/回退。
3. **显式能力声明 + 共享 Port 契约测试集（Port Compliance Suite）**：
   - 不同 Provider 的能力差异（如是否支持 CAS / 条件写 / 特定隔离级）以显式 `ProviderCapabilities` 传入 `core/`，禁止在适配器内部静默降级。
   - 在 `verify/contracts_mutants/` 为每个 Port 维护一份共享契约测试，**所有 Provider 必须全量通过**，验收其原子性、幂等性与超时/取消行为。

---

## 六、不变量台账、跨模块合约与版本演进（`spec/invariants.md`）

用一张统一台账把业务底线、模型、代码断言与 CI 门禁串联起来；**每条不变量同时保留业务人话与精确规约**，业务方不懂 DDD 或形式化符号也能直接审阅与拍板：

```markdown
| ID | 类别 | 业务人话底线 | 精确规约陈述 | 核心归属 | 对应验证槽位与门禁 | 负向反空洞用例 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| INV-S1 | Safety | 已被踢下线的旧机器绝不能再篡改数据 | `req.fence < state.fence` 时写入必被拒绝 | core/fsm/lease | 槽位 2 (BFS) + 槽位 5 (DST) | test_neg_stale_fence |
| INV-L1 | Liveness | 迁移中途断网最终必能恢复运行或清理掉，不会永久卡死 | 公平调度下，`Migrating` 终将收敛至 `Running` 或 `Destroyed` | core/fsm/lifecycle | 槽位 2 (TLA+ 活性) | test_neg_stuck_migrate |
| INV-SEC1 | Security | 任何客户绝不能看到、改动，或通过报错/缓存感知其他客户的数据 | 访问控制 + 双轨迹非干扰（租户 B 任意操作不改变租户 A 观测输出） | core/policy/auth | 槽位 1 + 槽位 4 (Lean 4) + 槽位 5 (双轨迹) | test_neg_cross_tenant |
| INV-UPG1 | Upgrade | 滚动升级与升级失败回滚不丢状态、不破坏正在运行的实例 | `migrate(s_v1)` 必满足 `invariants_v2`；v1/v2 混跑不违反 Safety | core/fsm/lifecycle | 槽位 5 (升级透镜 + 混跑测试) | test_neg_v1_v2_drift |
```

### 1. 跨模块 Assume-Guarantee 合约
多子系统交互时避免联合穷举爆炸与“夹缝漏检”，在台账附一张模块合约表，分别验证各模块满足自身 `Guarantees`，再校验上游 `Guarantees ⇒ 下游 Assumes`：

```markdown
| 模块 | Assumes（依赖上游保证） | Guarantees（自身对外保证） |
| :--- | :--- | :--- |
| `core/fsm/volume` | 生命周期模块在 `VolumeAttached` 时绝不发 `Destroy` | 同一逻辑卷任意时刻至多归属一个有效 `fence_token` |
```

### 2. 跨版本滚动升级透镜（Schema-Evolution）
凡涉及持久化状态或跨节点协议的版本演进，显式定义 `migrate: State_v1 -> State_v2`（及必要时的 `downgrade`），并在 `verify/sim_concurrency/` 验证两条铁律：
- **迁移保不变式**：任意合法 `v1` 状态经 `migrate` 后必通过 `check_invariants_v2`；
- **混跑兼容**：模拟 `v1` 与 `v2` 节点同时读写同一份存储/消息流，确认不破坏 Safety 且回滚不丢关键围栏字段。

### 3. Hyperproperty 双轨迹自组合测试（防隐蔽侧信道与优化失真）
在 `core/` 纯核上同时驱动两份实例 `sys1`、`sys2` 做最小成本双轨迹验证：
- **真跨租户非干扰**：`sys1` 只喂租户 A 的随机操作流，`sys2` 喂相同 A 操作流 + 任意穿插租户 B 操作；每步断言租户 A 在两实例里的返回值、错误码（防 `404` vs `403` 泄漏）与状态投影完全一致；
- **透明性与优化等价**：正常流 vs 中途随机插休眠唤醒/重启流，或朴素参考核 vs 激进优化核，断言观测输出恒等。

---

## 七、按项目规模裁剪结构（避免杀鸡用牛刀）

| 项目规模 | 推荐最小结构 | 说明 |
| :--- | :--- | :--- |
| **小型库 / 单服务** | `src/core/` + `src/shell/` + `tests/verify/` | 合并 `ports/` 到 `shell/` 内部接口，用文档注释替代 `spec/proofs/`，先落槽位 1、2、3、6 |
| **中型控制面 / 存储服务** | 完整 5 环（单仓库多模块/多包） | 用依赖 Lint 强制 `core/` 零 I/O；核心状态机上 BFS + DST + 多后端差分神谕 |
| **大型分布式 / 多进程基础设施** | Workspace / Monorepo：`core-*`、`ports-*`、`shell-*`、`spec/`、`verify/` | `core-*` 独立发包且零异步依赖；`shell-*` 按进程角色拆分；关键决策核引入 TLA+ 与 Lean 4 |

---

## 八、现有 DDD / 传统分层项目的 4 步渐进迁移（Strangler Fig）

禁止“停产半年重写”。按以下步骤逐模块绞杀迁移：

1. **先立围栏与台账**：新增 `spec/invariants.md` 与 `core/` 目录，先给 `core/` 配好依赖倒置与禁用 API 的静态 Lint，确保新写的核心代码零污染。
2. **挑最痛的 1 个状态机先抽核**：选历史线上 bug 最多、状态分支最乱的一个子系统（如生命周期、订单、租约、GC），把散落在 Service / DAO / Handler 里的条件跳转收进 `core/fsm/<subsys>/` 的 5 文件结构；旧 Service 退化为调 `step()` 的薄壳。
3. **拉齐外壳与验证闭环**：把外壳改造成“先落盘后执行 Effect + CAS 更新”，立刻接上槽位 2（BFS 穷举）、槽位 5（Cancel-Safety / 多后端差分）与槽位 6（变异测试），并通过负向注入确认能复现历史真实事故。
4. **按风险向外扩圈**：每迁移完一个子系统就锁进必过 CI 门禁；仅对最顶层的一票否决策略/协议补建 `spec/protocol/`（TLA+）或 `spec/proofs/`（Lean 4）。

---

## 九、结构腐化反模式自查（出现即告警）

- **`core/` 被渗透**：核心目录里出现 `async/await`、全局单例、读取环境变量、调用系统时钟或直接写日志。
- **状态逻辑多处拷贝**：同一实体的合法跳转校验同时散落在 API 层、Service 层、多个存储后端的 SQL `WHERE` 子句里。
- **先执行副作用再落盘**：外壳在事务提交前就发 RPC / 写对象存储，或把中间进行态留在内存变量而不写入 `core/fsm/state`。
- **模型与代码脱节**：`spec/` 里的状态名、动作名与 `core/fsm/` 无法一一对应，导致改代码后模型迅速过期。
- **断言碎片化**：不变量散落在零散单测里，没有沉淀到 `core/fsm/*/*/invariants.*` 与 `spec/invariants.md`。
- **平铺 `fsm/` 或过度建模**：把几十个 P0/P1/P2 状态机无分层平铺在一个目录下，或强行把单次请求/连接缓冲等 P2 瞬态状态塞进形式化纯核；反过来，放任 `shell/` 里长出多 `bool`/`Option<Handle>` 组合（尤其带 `#[allow(clippy::struct_excessive_bools)]`）、不对称清理或槽位复用漏清安全标志。
- **控制面与数据面混淆**：试图把 `ext4`/块存储/零拷贝/SIMD/GPU 等热点数据面塞进纯核，正确做法是让 `core/fsm/` 只管资源/块/页生命周期控制面，热路径留在 `shell/` 原生实现并通过显式 `Effect` 对接。
- **空洞 Trace Validation**：运行时轨迹校验只覆盖快乐路径（Happy Path），从不度量 `Ambiguous`/`Rejected`/`Cancel` 故障分支覆盖率，造成虚假绿灯。
