# OysterCat 原创自定义皮肤规范（`.ocskin` Specification v1.0）

## 1. 设计目标与知识产权声明
`.ocskin`（OysterCat Skin Format v1.0）是本项目**100% 原创设计**的程序化着色器与形态描述规范，专为《桌面猫语（Project Oyster）》的 2D 分层骨骼与 GPU Shader 毛色渲染管线打造，不依赖或复制任何第三方桌面宠物的皮肤格式、骨骼定义或社区素材，天然规避版权与协议纠纷，并面向 Steam 创意工坊开放。

## 2. 核心理念：参数化 Shader 毛色 + 体型形态学
相比传统的“逐张静态贴图”或“外部贝塞尔路径补丁”，`.ocskin` 采用两层原创表达：
1. **GPU Shader 程序化毛色层（`coat`）**：通过 `pattern_type` + `pattern_seed` + `pattern_scale` 在片元着色器中实时生成虎斑、三花有机斑块、礼服面具、暹罗重点色、星尘渐变、斑点等自然毛纹，并自带柔和边缘高光与赛璐璐阴影。
2. **形态学轮廓参数（`silhouette`）**：支持调节耳型（立耳 `pointed` / 圆耳 `rounded` / 折耳 `folded`）、尾巴蓬松度（`tail_fluffiness`）、体态圆润度（`body_chubbiness`），无需额外美术贴图即可区分折耳猫、布偶猫、大橘与瘦长暹罗。

## 3. 文件规范与安全限制
- **扩展名**：`.ocskin.json` 或 `.ocskin`（UTF-8 编码纯 JSON）
- **体积上限**：`256 KB`（纯参数化皮肤通常仅 1~2 KB，极致轻量安全）
- **格式标识**：`"schema": "oystercat.skin.v1"`
- **严格校验**：解析器强制校验颜色 `#RRGGBB` 格式、数值范围、枚举白名单及字段长度，拒绝任何未知格式或非法注入。

## 4. Schema v1.0 完整示例

```json
{
  "schema": "oystercat.skin.v1",
  "meta": {
    "id": "matcha_cream_cat",
    "display_name": "抹茶奶盖喵",
    "author": "Oyster Creator",
    "license": "CC-BY-4.0",
    "description": "清新抹茶奶盖虎斑配色，带圆耳与蓬松大尾巴。",
    "unlock_price": 0,
    "tags": ["original", "pastel", "tabby"]
  },
  "coat": {
    "base_color": "#A7E3C1",
    "belly_color": "#F3FBF6",
    "paw_pad_color": "#F6A8BE",
    "nose_color": "#F08CAE",
    "ear_inner_color": "#F8C2D4",
    "outline_color": "#263B31",
    "eye_left_color": "#1E6F50",
    "eye_right_color": "#1E6F50",
    "pattern_type": "tabby",
    "pattern_primary_color": "#4CA87A",
    "pattern_secondary_color": "#FFFFFF",
    "pattern_scale": 1.15,
    "pattern_seed": 42
  },
  "silhouette": {
    "ear_style": "rounded",
    "tail_fluffiness": 1.25,
    "body_chubbiness": 1.08
  },
  "desk_theme": {
    "desk_wood_color": "#DFC29D",
    "keyboard_case_color": "#F0FDF4",
    "keycap_accent_color": "#22A06B"
  }
}
```

## 5. 支持的 `pattern_type` 枚举
| 枚举值 | 视觉效果 |
| :--- | :--- |
| `solid` | 纯色丝滑毛发 + 柔和腹毛与边缘高光 |
| `tabby` | 经典鲭鱼虎斑条纹（额头 M 纹 + 背部条纹） |
| `calico` | 有机三花双色斑块（由 `pattern_seed` 控制随机分布） |
| `tuxedo` | 经典燕尾服面具 + 白色胸口/手套 |
| `siamese` | 焦糖重点色渐变（面罩、耳尖、尾尖加深） |
| `spotted` | 豹猫/奶牛斑点分布 |
| `starlight` | 梦幻渐变星空毛色 + 细碎微光 |
