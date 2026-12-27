---
id: hontounihelper
name: 本当にヘルパー(hontouniHelper)
summary: 電子書籍の honto ビューアで、読み終えたら次の巻へ自動で進み、本を開くと自動で全画面にする常駐アプリ
started: 2026-12-26
category: アプリ・Web
tags: [Delphi, VCL, Windows, 常駐アプリ, 電子書籍, MIT License]
private: false
urls:
  - https://github.com/mikekoma/hontouniHelper GitHub
  - https://github.com/mikekoma/hontouniHelper/releases ダウンロード
cover: docs/cover.png
images:
  - images/menu.png
  - images/log.png
---

# 本当にヘルパー(hontouniHelper)

Windows 版の「hontoビューアアプリ」で、単行本を続けて読むときの手間を減らすアプリ。個人が作った非公式のもので、ビューアの提供元とは関係ない。

## できること

- 最後まで読んで「続きを読む」ボタンが出ると、自動で押して次の巻へ進む
- 本を開くと、自動で全画面にする
- トレイメニューから、ビューアの起動と、開いている本をまとめて終了
- 開いた本の履歴を表示する。記録はオフにもできる
- 一時停止すると、自動の操作を止める

ボタンを押すときも、マウスカーソルは動かない。

## 作り

- Delphi(VCL)、64bit の Windows アプリ。Windows 11 で動作を確認
- ビューアのウィンドウを監視し、ボタンを操作する
- インストールは不要。設定とログは exe と同じフォルダに保存し、レジストリは使わない
- ビルドと配布用の zip の作成は、バッチファイルで行う
- MIT License

## 経緯

- 2026-12-26 作成し、GitHub で v1.0.0 から v1.4.0 までを公開
