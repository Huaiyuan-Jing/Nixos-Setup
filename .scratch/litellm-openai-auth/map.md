# LiteLLM 复用 OpenCode 的 ChatGPT/Codex OAuth — 研究笔记 (map)

> 研究底稿（map），非 ticket；无 `Status:` 认领、无已批准工作、无子决策票。不包含凭据，无鉴权调用。pinned 版本见文末。
> 结论先行：不能靠"指向同一 auth.json"复用，也不能靠字段拷贝共享；共享同一 OAuth grant 需要真实适配器改造。本仓库推荐**独立专用登录**（仅提案）。代理当前只有 Go→DeepSeek→Gemini 链，无任何真实 OpenAI/chatgpt 部署。

> 已批准实现 spec（2026-09-08）：见同目录 [`spec.md`](spec.md)。本 map 保留为研究历史；spec 记录了与旧链路（Go）相关的最终取舍。

## 1. 当前架构与本问题落点

- 代理 `../../modules/llm-router/llm-router.nix`：`services.litellm`（nixpkgs 模块）以 **DynamicUser + ProtectHome** 运行、stateDir `/var/lib/litellm`；provider 密钥运行时经 `/run/llm-router.env` 注入（`../../scripts/llm-router-up.sh` 渲染自 pass）。`llmRouter.models` 默认链为 Go→DeepSeek→Gemini，**未含任何 OpenAI**。
- `../../modules/opencode/opencode.nix` 只新增 `provider.litellm`，**未禁用内置 `openai` provider** → opencode 自身可保有 openai 登录（OAuth 或 api key）。
- 若引入 chatgpt/OpenAI 部署，`../../checks/16-opencode-router.nix`（两主机一致、无密钥字面量）需随之扩展。

## 2. 两种 OpenAI 凭据（不可互换）

| | ChatGPT/Codex 订阅 OAuth | 普通 OpenAI 平台 API key |
|---|---|---|
| OpenCode 记录 | `type:"oauth"` | `type:"api"` |
| LiteLLM provider | `chatgpt/`（OAuth device flow） | `openai/`（`api_key`） |
| 端点 | 非公开 `chatgpt.com/backend-api/codex/responses` | 公开 platform 端点 |
| 计费 | ChatGPT/Codex 账户对应的订阅额度（具体套餐与模型支持待验证） | 平台按量 |
| 互转 | — | — 不可互相转换；订阅 OAuth ≠ 平台 key |

## 3. auth 落盘对比（provider 索引 map vs 扁平单记录）

| | OpenCode `auth.json` | LiteLLM chatgpt token 文件 |
|---|---|---|
| 位置 | `~/.local/share/opencode/auth.json` | `~/.config/litellm/chatgpt/auth.json`（目录/文件名可经 `CHATGPT_TOKEN_DIR`/`CHATGPT_AUTH_FILE` 改） |
| 结构 | **provider 索引 map** `{ "<providerId>": Info, … }` | **扁平单记录**（仅本 provider） |
| 键名 | `type` + `access`/`refresh`/`expires`/`accountId?` | `access_token`/`refresh_token`/`id_token`/`expires_at`/`account_id` |
| `expires` 单位 | **epoch 毫秒** | **epoch 秒** |
| `id_token` | 从不落盘 | 持久化；exchange 与 refresh 响应均要求 |
| 写权限 | 0600 | 默认 umask |

## 4. LiteLLM `chatgpt` 原生行为（v1.98.0 = 本仓库 pinned nixpkgs 版本）

- OAuth device-code 登录；请求时读 token 文件：有效则用，过期/缺失则 refresh，**refresh 失败或无 refresh_token 时回落到交互式设备登录**（headless 服务表现为 journal 打印设备码并轮询）。
- refresh 会把响应中的新 refresh token 写回（未给则保留旧值）——**服务器是否轮换 refresh token 未验证**。
- chat/completions→responses 桥存在：`litellm/main.py` 的 `responses_api_bridge_check`（#L997）与桥接段（#L5460-L5515），handler 在 `litellm/completion_extras/litellm_responses_transformation/handler.py`；需模型元数据 `mode: "responses"` 才会走桥。**streaming / 工具调用 / 经 alias 链的 fallback 端到端兼容性均未测试**。

## 5. 不能"直接指向 / 字段拷贝共享"的原因

1. **键名不匹配**：LLM 读 `access_token`/`refresh_token`，OC 记 `access`/`refresh` → 读空即触发交互式登录。
2. **单位不匹配**：OC 毫秒 vs LLM 秒 → 照搬后 LLM 把过期时间读成"极远期"而永不刷新，直到后端 401。
3. **目录语义 + 同名碰撞（关键）**：`CHATGPT_TOKEN_DIR` 是**目录**，默认文件名 `auth.json` 恰与 OC 文件同名。若指向 OC 所在目录：LLM 发起设备码时先读入该文件并追加 `device_code_requested_at` 写回（污染 provider 索引 map），随后成功登录/刷新又以扁平 schema **整文件覆盖** → 抹掉全部 provider 记录。
4. **信息缺失**：OC 不落 `id_token`、账户键为 `accountId`；LLM 在 exchange/refresh 校验与 `ChatGPT-Account-Id` 头需要这些字段。

## 6. 推荐与备选

**A. 独立专用状态的 LiteLLM ChatGPT 登录（推荐，proposed，未实施）**：一次性 device flow 把 token 播种到独立目录（如 `/var/lib/litellm/chatgpt/`），`llm-router-up.sh` 注入 `CHATGPT_TOKEN_DIR=<目录>`。与 OpenCode 零耦合、无覆盖风险。
- 仅提案：落地需模块声明该 env 与可写 state 目录、播种/引导步骤、`checks/16` 与测试调整；**不承诺"刷新永续"**——刷新依赖 refresh token 与服务器策略，失效仍会回落交互式登录（headless 需人工从 journal 读码）。

**B. 共享同一 OAuth grant（不推荐，除非引入真实适配器）**：两端同 client、同刷新端点只是"凭据可互刷"的必要条件，不等于安全共享。两端都会在刷新响应后写回新 token，两个独立副本并发刷新存在**竞态/互作废**风险（轮换语义未验证）。需要真实的适配器/authenticator 改动确立**单一刷新所有者 + 串行化同步**，不是字段拷贝脚本可解；本文不给出"可行示例"。

**C. 普通 API key（另一产品）**：OpenCode 里已存在的 `type:"api"` 平台 key **可以**经 pass/运行时注入复用于 `openai/` 部署（这是真正的可复用项）；但 **ChatGPT 订阅 OAuth 无法转换为平台 key**。代理链当前不含此类部署。

## 7. 未验证 / 开放决策

- 未验证：refresh token 轮换与两副本并发互斥；chat→responses 桥的 streaming/工具/fallback 兼容性；订阅层级与模型可用面（OpenCode 有 allowlist 过滤，LiteLLM 无）；data-residency 账号（LiteLLM 未发现 residency 头处理，OpenCode 有）；非公开 codex 后端稳定性与账号策略；单账号并发 grant 上限。
- 开放决策（不在此认领）：走 alias（依赖 `mode: responses` 桥）还是独立 responses 通道；A 用同账号第二 grant 还是独立账号；token 落点与播种流程；`checks/16` 扩展方式；是否值得为 B 做适配器改造。

## 8. 引用（pinned，非 dev）

- LiteLLM `v1.98.0`：https://github.com/BerriAI/litellm/blob/v1.98.0/litellm/llms/chatgpt/authenticator.py 、https://github.com/BerriAI/litellm/blob/v1.98.0/litellm/llms/chatgpt/common_utils.py 、https://github.com/BerriAI/litellm/blob/v1.98.0/litellm/main.py#L997 、https://github.com/BerriAI/litellm/blob/v1.98.0/litellm/main.py#L5460-L5515 、https://github.com/BerriAI/litellm/blob/v1.98.0/litellm/completion_extras/litellm_responses_transformation/handler.py ；文档 https://docs.litellm.ai/docs/providers/chatgpt
- OpenCode pinned `d6855b6b47a8433462ac6aeeba882ccf734cb7f1`：https://github.com/anomalyco/opencode/blob/d6855b6b47a8433462ac6aeeba882ccf734cb7f1/packages/opencode/src/auth/index.ts 、https://github.com/anomalyco/opencode/blob/d6855b6b47a8433462ac6aeeba882ccf734cb7f1/packages/opencode/src/plugin/openai/codex.ts
- 本仓库（自本 map 目录起）：`../../modules/llm-router/llm-router.nix`、`../../modules/opencode/opencode.nix`、`../../scripts/llm-router-up.sh`、`../../checks/16-opencode-router.nix`、`../../modules/opencode/CONTEXT.md`、`../../flake.lock`（opencode `d6855b6`；nixpkgs litellm 1.98.0）
