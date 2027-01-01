# create-delight-skins

《机械动力：齿轮盛宴》小圈子联机用的离线皮肤源，格式是 **CustomSkinLoader 的 CustomSkinAPI**。

只解决一件事：5 个离线账号各自带着自己的皮肤，别人也能看见，而且粗细手臂不会串。

## 目录结构

```
skins/<玩家名>/skin.png     手工放，64x64 或 64x32
skins/<玩家名>/model.txt    手工放，default（粗臂）或 slim（细臂），不写默认 default
textures/<sha256>           自动生成，文件名就是内容哈希，不带扩展名
csl/<玩家名>.json           自动生成，CSL 实际拉取的 profile
manifest.json               自动生成，仅供人看
```

`textures/` 和 `csl/` 不要手改。往 `skins/` 里 push 之后，GitHub Action 会自动重建这两处。

## 客户端 root 怎么写

CSL 是**字符串拼接**，不是路径解析（见 `CustomSkinAPI.java` 的 `toJsonUrl` / `toUserProfile`）：

```
profile  = root + 玩家名 + ".json"
材质     = root + "textures/" + 哈希
```

所以 root **必须带结尾斜杠**：

```
https://<镜像域名>/csl/        ✓
https://<镜像域名>/csl         ✗ 会拼成 .../cslRERE.json
```

## 为什么一个 profile 只能有一种模型

CSL 源码里同一个 profile 遇到第二个皮肤模型会直接跳过：

```java
if (ModelManager0.isSkin(enumModel))
    if (hasSkin) continue;
    else hasSkin = true;
```

所以 `skins` 里只能出现一个 key。粗臂写 `default`，细臂写 `slim`，不能两个都给。

## 换皮肤会立刻生效吗

会。材质文件名就是内容哈希，换图就换 URL，天然绕过缓存，不需要另造版本号。
若走 jsDelivr 这类带 `@main` 的 CDN，注意它有小时级缓存，必要时手动 purge。
