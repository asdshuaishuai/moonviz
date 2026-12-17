// WASM 引擎加载器：在浏览器与 Node（≥22）宿主中实例化 moonviz.wasm。
//
// 引擎以 wasm-gc 编译并启用 JS String Builtins——MoonBit String 与宿主字符串
// 直接互通，无需跨边界编解码。宿主需支持：
//   - WebAssembly GC（Chrome 119+ / Node 22+ / Firefox 120+ / Safari 18.2+）
//   - js-string builtins 编译选项（Chrome/Node 已默认支持）

import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const HERE = dirname(fileURLToPath(import.meta.url));
const WASM_PATH = join(HERE, 'dist', 'moonviz.wasm');

/** 宿主字节来源：Node 读文件；浏览器由调用方传入 Response/ArrayBuffer。 */
async function defaultBytes() {
  return readFile(WASM_PATH);
}

async function instantiate(bytes) {
  const module = new WebAssembly.Module(bytes, {
    builtins: ['js-string'],
    importedStringConstants: '_',
  });
  try {
    return new WebAssembly.Instance(module, {}).exports;
  } catch (e) {
    // imported string constants 需要 V8 较新版本：Node 24+ / Chrome 119+ /
    // Firefox 120+ / Safari 18.2+。Node 22 的 V8 尚未默认启用。
    if (e.message && e.message.includes('module "_"')) {
      throw new Error(
        'This runtime lacks JS-string builtins support (imported string constants). ' +
          'Use Node 24+ or a current browser (Chrome 119+, Firefox 120+, Safari 18.2+).',
      );
    }
    throw e;
  }
}

/**
 * 创建 WASM 引擎实例。
 *
 * ```js
 * import { createEngine } from 'moonviz-engine-wasm';
 * const engine = await createEngine();          // Node：自动读包内 wasm
 * const view = engine.render(mbt);              // 同步！无子进程、无工具链
 * ```
 *
 * 浏览器：`createEngine(await fetch('/moonviz.wasm').then(r => r.arrayBuffer()))`
 *
 * @param {BufferSource|Response} [source]
 */
export async function createEngine(source) {
  let bytes;
  if (source instanceof Response) bytes = await source.arrayBuffer();
  else if (source) bytes = source;
  else bytes = await defaultBytes();
  const exports = await instantiate(bytes);

  return {
    /** 引擎版本信息（JSON 字符串）。 */
    version: () => JSON.parse(exports.version_info()),

    /**
     * 从 `.mbt.md` 源码完整重建视觉（AgentGate 级重载）。
     * @param {string} mbt 完整 .mbt.md 源码
     * @returns {{ok:boolean, entry?:string, flows?:Array, artboards?:Array, error?:string}}
     *   artboards 每项含 { id, width, height, svg, nodes }
     */
    render(mbt) {
      return JSON.parse(exports.render_mbt(mbt));
    },

    /**
     * 校验 `.mbt.md`（不渲染）。
     * @returns {{ok:boolean, entry?:string, revision?:number, blockKinds?:object, error?:string}}
     */
    validate(mbt) {
      return JSON.parse(exports.validate_mbt(mbt));
    },

    /**
     * 预设组件库清单（当前实测 65 组件 / 8 分类 / 115 变体；条数随注册
     * 表演进，漂移由 core/agent_test.mbt 的组件目录回归锚锚定）。
     * @returns {Array<{id:string,kind:string,category:string,variants:string[]}>}
     */
    listComponents() {
      return JSON.parse(exports.list_components());
    },

    /**
     * 导出可交互 HTML 原型（单文件自包含）：节点级 flow/⚡ 词汇表绑定、
     * 组件状态 CSS 变体、导航栈与 toast。
     * @param {string} mbt 完整 .mbt.md 源码
     * @returns {{ok:boolean, html?:string, error?:string}}
     */
    exportHtml(mbt) {
      return JSON.parse(exports.export_html(mbt));
    },

    /** op 面字典（全部 mutating op：op/usage/category/gates；条数随注册表演进，由 core/ops_registry_wbtest 锚定）。 */
    listOps() {
      return JSON.parse(exports.list_ops());
    },

    /** 主题清单（name/display_name/is_dark）。 */
    listThemes() {
      return JSON.parse(exports.list_themes());
    },

    /** 默认设计令牌清单（colors/spacing/radii/typography）。 */
    listTokens() {
      return JSON.parse(exports.list_tokens());
    },

    // ── 会话 API（i32 句柄；对齐 CLI/MCP 会话型能力）──

    /** 打开有状态会话，返回句柄（<0 = 错误）。 */
    sessionOpen(mbt) {
      return exports.session_open(mbt);
    },

    /** 应用 mutating op（gate: 'agent' | 'human'）。返回 { ok, mbt }。 */
    sessionApply(handle, op, gate = 'human') {
      const fn = gate === 'agent' ? exports.session_apply_agent : exports.session_apply_human;
      return JSON.parse(fn(handle, op));
    },

    /** 画板级 SVG 导出。 */
    sessionExportSvg(handle, artboard) {
      return JSON.parse(exports.session_export_svg(handle, artboard));
    },

    /** 设计 Lint。 */
    sessionLint(handle, artboard) {
      return JSON.parse(exports.session_lint(handle, artboard));
    },

    /** AI 设计批评。 */
    sessionCritique(handle, artboard) {
      return JSON.parse(exports.session_critique(handle, artboard));
    },

    /** 交互清单。 */
    sessionInteractions(handle, artboard) {
      return JSON.parse(exports.session_interactions(handle, artboard));
    },

    /** 原型运行时 tap 命中。x/y 为画板坐标。成功信封带 canonical mbt（⚡ set_text/set_state 会写穿会话文档）。 */
    sessionTap(handle, artboard, x, y) {
      return JSON.parse(exports.session_tap(handle, artboard, x, y));
    },

    /**
     * 自然语言布局意图（居中 | 垂直排列 | 等宽 | 间距 N …）。
     * 成功信封带 canonical mbt——按 canonical 交换的宿主应保存它供下次 sessionOpen 使用。
     */
    sessionConstrain(handle, artboard, intent) {
      return JSON.parse(exports.session_constrain(handle, artboard, intent));
    },

    /**
     * 自动修复（违规严格下降才提交）。成功信封带 canonical mbt（含 fixes=0 的零修复路径）。
     */
    sessionAutoFix(handle, artboard) {
      return JSON.parse(exports.session_auto_fix(handle, artboard));
    },

    /** 响应式变体（新建 _tablet/_desktop 画板）。成功信封带 canonical mbt（含新画板）。 */
    sessionGenerateResponsive(handle, artboard) {
      return JSON.parse(exports.session_generate_responsive(handle, artboard));
    },

    /**
     * 生成式 UI（执行策略第一级）：一句话意图 → 完整画板 + 报告
     * （autofix/missing/score）。新画板变更——成功信封带 canonical mbt，
     * 按 canonical 交换的宿主应保存它供下次 sessionOpen 使用。
     * 槽变体 session_generate_in 反向传参（槽语义表特例）：主槽 in_=design spec（issue #24 必带）、辅槽 arg=intent、三槽 arg2=name。
     */
    sessionGenerate(handle, intent, name) {
      // issue #24：session_generate 已改为 spec 必带（缺省返回
      // design_spec_required + 草案）；规范驱动请用 sessionGenerateSpec。
      return JSON.parse(exports.session_generate(handle, intent, name));
    },
    sessionGenerateSpec(handle, intent, name, spec) {
      // issue #24：spec 驱动生成。classic wasm 直传版（4 参数）。
      if (typeof exports.session_generate_spec !== 'function') {
        throw new Error('session_generate_spec requires a wasm build with the 75-export surface (0.1.11+); rebuild or re-vendor the engine wasm');
      }
      return JSON.parse(exports.session_generate_spec(handle, intent, name, spec));
    },

    /** 关闭会话。 */
    sessionClose(handle) {
      return exports.session_close(handle);
    },

    /** 当前活跃会话数（泄漏观测，issue #1）。 */
    sessionCount() {
      return exports.session_count();
    },

    /** 从 project JSON 快照打开会话（save→open 回灌，issue #4B）。 */
    sessionOpenProjectJson(projectJson) {
      return exports.session_open_project_json(projectJson);
    },

    /** 会话 JSON 快照（与 sessionOpenProjectJson 配对）。 */
    sessionSave(handle) {
      return JSON.parse(exports.session_save(handle));
    },

    /** 节点查询（统一信封 {ok, data}）。 */
    sessionQueryNodes(handle, artboard) {
      return JSON.parse(exports.session_query_nodes(handle, artboard));
    },

    /** 多 Agent 合并（只读信封 {ok, data}；spec 与 CLI `collab-merge` 同语法）。 */
    sessionCollabMerge(handle, spec) {
      return JSON.parse(exports.session_collab_merge(handle, spec));
    },

    /** 动画预设清单（只读信封 {ok, data}）。 */
    sessionAnimationPresets(handle) {
      return JSON.parse(exports.session_animation_presets(handle));
    },

    /** 单节点动画 CSS（只读信封 {ok, data}；node_id + preset）。 */
    sessionAnimationCss(handle, nodeId, preset) {
      return JSON.parse(exports.session_animation_css(handle, nodeId, preset));
    },

    /** 原型测试脚本（只读信封 {ok, data}；initial 为初始画板，script 为断言 DSL）。 */
    sessionProtest(handle, initial, script) {
      return JSON.parse(exports.session_protest(handle, initial, script));
    },

    /**
     * 变体探索（fork/score/merge；与 CLI `variants` 同文本规格）。
     * fork/merge 是改文档面：成功信封带 canonical mbt（宿主应保存供下次
     * sessionOpen 使用）；score 只读（data 为 {ok, scores}）。
     */
    sessionVariants(handle, line) {
      return JSON.parse(exports.session_variants(handle, line));
    },

    /** 其余 session_* 以 raw 导出直用（spec/infer/用户组件…）。改文档面（constrain/auto_fix/generate/responsive/tap/component_compile）成功信封均带 canonical mbt，宿主应保存供下次 sessionOpen 使用。 */
    raw: exports,
  };
}
