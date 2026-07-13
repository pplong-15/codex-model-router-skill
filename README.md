# Codex Model Router Skill

让 Codex 在开始任务时读取当前模型与推理档位，根据任务难度选择更合适的模型和速度，并以“建议切换”或“自动启动下一次运行”两种方式执行。

English: a fail-closed model and reasoning-effort router for Codex CLI, desktop, and IDE workflows.

## Why

Codex 的模型目录、账号可用范围和模型名称会变化。这个 Skill 不让模型凭自我描述猜测身份，而是分层读取：

1. 宿主或调用方明确传入的当前任务元数据。
2. `~/.codex/config.toml` 与项目 `.codex/config.toml` 的默认配置。
3. `codex debug models` 返回的现场模型目录。
4. OpenAI 官方公开的模型定位，只用于路由语义，不作为账号可用性证明。

它严格区分：

```text
configured != runtime verified
catalog visible != launch verified
launch verified != current session hot-switched
```

## What It Does

- 探测当前配置模型、推理档位、服务速度档位和现场模型目录。
- 把任务归入快速问答、简单修改、常规开发、调试、跨文件重构、架构、审查等场景。
- 分开选择模型能力和推理速度：`low / medium / high / xhigh`。
- 支持 `advisory`：给出精确模型、推理档位和切换方式，不执行新任务。
- 支持 `auto`：自动用目标模型和推理档位启动一个新的 `codex exec` 运行。
- 对当前已运行任务采用 fail-closed：只有宿主提供热切换控制时才自动切；否则给出 `/model` 建议。

## Quick Start

```bash
git clone https://github.com/pplong-15/codex-model-router-skill.git
cd codex-model-router-skill
./scripts/probe_codex_context.sh
./scripts/route_codex_model.sh --task "Refactor the authentication flow" --mode advisory
```

自动启动下一次运行：

```bash
./scripts/route_codex_model.sh \
  --task "Fix the failing parser tests" \
  --mode auto \
  --scope next-run \
  --prompt "Fix the failing parser tests and report the evidence" \
  --execute
```

`--execute` 会真实启动一次 Codex 运行并消耗相应额度。没有 `--execute` 时，自动模式只输出可审计的运行计划。

## Install As A Codex Skill

```bash
mkdir -p ~/.codex/skills
cp -R . ~/.codex/skills/codex-model-router
```

然后可自然语言调用：

```text
先检查当前模型和推理速度，再决定这个任务是否需要切换。
为这个审查任务自动选择合适的 Codex 模型，但先只给建议。
自动用合适模型启动下一次 Codex 运行。
```

## Routing Policy

当前官方语义会优先映射为：

- `Sol`：复杂、开放式、高价值、多步骤任务。
- `Terra`：日常开发、工具使用和一般专业工作。
- `Luna`：边界清晰、重复、批量、提取和转换任务。
- `Spark` 或 mini：低延迟编码迭代和简单任务。

最终可执行模型必须经过现场目录核验；目录缺失时会降级为建议或要求显式 `--allow-unlisted`。

## Reasoning Speed

- `low`：快速、明确、低风险、步骤少。
- `medium`：常规开发和需要一定规划的任务。
- `high`：复杂调试、跨文件重构、架构和多约束任务。
- `xhigh`：最难问题、审计、最终验证和高代价错误场景。

`service_tier=fast` 是独立的服务速度设置，不等于降低推理深度，也可能增加用量；只有传入 `--prefer-fast` 才会启用。

## Truth Status

- `instruction_present`: repository and `SKILL.md` exist.
- `smoke_passed`: probe, routing schemas, all built-in scenes, and fail-closed current-session behavior passed locally.
- `workflow_validated`: only after a real account successfully launches the selected model and verifies the resulting session metadata.

See [docs/standards-audit.md](docs/standards-audit.md) for the company-kernel compliance check.

## Official References

- [Codex models](https://developers.openai.com/codex/models)
- [Codex configuration reference](https://developers.openai.com/codex/config-reference)

## License

MIT
