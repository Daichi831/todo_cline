require 'rack'
require 'sqlite3'
require_relative 'simple_todo_app'

# Rack Lintを無効にして直接アプリを実行
run SimpleTodoApp.new
