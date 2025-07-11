require 'json'
require 'sqlite3'
require 'erb'

class SimpleTodoApp
  def initialize
    setup_database
  end

  def call(env)
    request = Rack::Request.new(env)
    
    case [request.request_method, request.path_info]
    when ['GET', '/']
      show_todos(request)
    when ['POST', '/todos']
      create_todo(request)
    when ['POST', '/todos/toggle']
      toggle_todo(request)
    when ['POST', '/todos/delete']
      delete_todo(request)
    when ['GET', '/style.css']
      serve_css
    else
      [404, {'content-type' => 'text/html'}, ['Not Found']]
    end
  end

  private

  def setup_database
    @db = SQLite3::Database.new('todos.db')
    @db.execute <<-SQL
      CREATE TABLE IF NOT EXISTS todos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        completed INTEGER DEFAULT 0,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME DEFAULT CURRENT_TIMESTAMP
      );
    SQL
  end

  def show_todos(request)
    todos = @db.execute("SELECT * FROM todos ORDER BY created_at DESC")
    html = generate_html(todos)
    [200, {'content-type' => 'text/html'}, [html]]
  end

  def create_todo(request)
    title = request.params['title']
    description = request.params['description']
    
    if title && !title.strip.empty?
      @db.execute("INSERT INTO todos (title, description) VALUES (?, ?)", [title, description])
    end
    
    [302, {'location' => '/'}, []]
  end

  def toggle_todo(request)
    id = request.params['id']
    @db.execute("UPDATE todos SET completed = 1 - completed, updated_at = CURRENT_TIMESTAMP WHERE id = ?", [id])
    [302, {'location' => '/'}, []]
  end

  def delete_todo(request)
    id = request.params['id']
    @db.execute("DELETE FROM todos WHERE id = ?", [id])
    [302, {'location' => '/'}, []]
  end

  def serve_css
    css = File.read('app/assets/stylesheets/application.css')
    [200, {'content-type' => 'text/css'}, [css]]
  end

  def generate_html(todos)
    completed_count = todos.count { |todo| todo[3] == 1 }
    pending_count = todos.count { |todo| todo[3] == 0 }
    
    <<-HTML
<!DOCTYPE html>
<html lang="ja">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>TODOアプリ</title>
    <link rel="stylesheet" href="/style.css">
</head>
<body>
    <div class="container">
        <h1 class="title">TODOアプリ</h1>
        
        <!-- 新しいTODO追加フォーム -->
        <div class="card mb-4">
            <div class="card-header">
                <h2 class="card-title">新しいTODOを追加</h2>
            </div>
            <div class="card-body">
                <form action="/todos" method="post" class="todo-form">
                    <div class="form-group">
                        <label for="title" class="form-label">タイトル</label>
                        <input type="text" name="title" id="title" class="form-control" placeholder="TODOのタイトルを入力してください" required>
                    </div>
                    <div class="form-group">
                        <label for="description" class="form-label">説明</label>
                        <textarea name="description" id="description" class="form-control" rows="3" placeholder="詳細な説明（任意）"></textarea>
                    </div>
                    <div class="form-actions">
                        <button type="submit" class="btn btn-primary">追加</button>
                    </div>
                </form>
            </div>
        </div>

        <!-- TODOリスト -->
        <div class="card">
            <div class="card-header">
                <h2 class="card-title">TODOリスト</h2>
                <div class="todo-stats">
                    <span class="badge badge-info">全体: #{todos.length}</span>
                    <span class="badge badge-warning">未完了: #{pending_count}</span>
                    <span class="badge badge-success">完了: #{completed_count}</span>
                </div>
            </div>
            <div class="card-body">
                #{todos.empty? ? empty_state_html : todos_list_html(todos)}
            </div>
        </div>
    </div>
</body>
</html>
    HTML
  end

  def empty_state_html
    <<-HTML
    <div class="empty-state">
        <p class="text-muted">まだTODOがありません。上のフォームから新しいTODOを追加してください。</p>
    </div>
    HTML
  end

  def todos_list_html(todos)
    html = '<div class="todo-list">'
    todos.each do |todo|
      id, title, description, completed, created_at, updated_at = todo
      completed_class = completed == 1 ? 'completed' : ''
      completed_text_class = completed == 1 ? 'completed-text' : ''
      toggle_text = completed == 1 ? '未完了に戻す' : '完了'
      toggle_btn_class = completed == 1 ? 'btn-warning' : 'btn-success'
      
      html += <<-HTML
      <div class="todo-item #{completed_class}">
          <div class="todo-content">
              <div class="todo-header">
                  <h3 class="todo-title #{completed_text_class}">#{escape_html(title)}</h3>
                  <div class="todo-actions">
                      <form action="/todos/toggle" method="post" style="display: inline;">
                          <input type="hidden" name="id" value="#{id}">
                          <button type="submit" class="btn btn-sm #{toggle_btn_class}">#{toggle_text}</button>
                      </form>
                      <form action="/todos/delete" method="post" style="display: inline;" onsubmit="return confirm('本当に削除しますか？')">
                          <input type="hidden" name="id" value="#{id}">
                          <button type="submit" class="btn btn-sm btn-danger">削除</button>
                      </form>
                  </div>
              </div>
              #{description && !description.strip.empty? ? "<p class=\"todo-description #{completed_text_class}\">#{escape_html(description).gsub("\n", "<br>")}</p>" : ''}
              <div class="todo-meta">
                  <small class="text-muted">
                      作成日: #{format_datetime(created_at)}
                      #{updated_at != created_at ? "| 更新日: #{format_datetime(updated_at)}" : ''}
                  </small>
              </div>
          </div>
      </div>
      HTML
    end
    html += '</div>'
    html
  end

  def escape_html(text)
    return '' unless text
    text.to_s.gsub('&', '&amp;').gsub('<', '&lt;').gsub('>', '&gt;').gsub('"', '&quot;').gsub("'", '&#39;')
  end

  def format_datetime(datetime_str)
    return '' unless datetime_str
    # SQLiteの日時文字列をフォーマット
    datetime_str.gsub(/(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})/, '\1年\2月\3日 \4:\5')
  end
end
