@echo off
rem Godot 本体の場所。別の場所に移したらここを書き換える。
set "GODOT=D:\godot_cli\z\Godot_v4.6.3-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot が見つかりません: %GODOT%
  echo このファイルの GODOT= の行を、Godot_v4.6.3-stable_win64.exe の場所に書き換えてください。
  pause
  exit /b 1
)
rem タイトルとキャラクター作成を飛ばして、すぐにゲーム画面を開く
start "" "%GODOT%" --path "%~dp0." "res://world/main.tscn" %*
