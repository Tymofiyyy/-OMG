// reset-database.js - Скрипт для створення та перезапуску бази даних з таблицями енергії
const { Pool } = require('pg');
require('dotenv').config();

// Створюємо підключення до PostgreSQL
const pool = new Pool({
  user: process.env.DB_USER || 'iot_user',
  host: process.env.DB_HOST || 'localhost',
  database: process.env.DB_NAME || 'iot_devices',
  password: process.env.DB_PASSWORD || 'Tomwoker159357',
  port: process.env.DB_PORT || 5432,
});

async function resetDatabase() {
  const client = await pool.connect();
  
  try {
    console.log('🗑️  Видаляємо старі таблиці...');
    
    // Видаляємо таблиці в правильному порядку (через foreign keys)
    await client.query('DROP TABLE IF EXISTS daily_energy CASCADE');
    await client.query('DROP TABLE IF EXISTS energy_data CASCADE');
    await client.query('DROP TABLE IF EXISTS device_history CASCADE');
    await client.query('DROP TABLE IF EXISTS user_devices CASCADE');
    await client.query('DROP TABLE IF EXISTS devices CASCADE');
    await client.query('DROP TABLE IF EXISTS users CASCADE');
    
    console.log('✅ Старі таблиці видалено');
    
    console.log('🏗️  Створюємо нові таблиці...');
    
    // Створюємо таблицю користувачів
    await client.query(`
      CREATE TABLE users (
        id SERIAL PRIMARY KEY,
        google_id VARCHAR(255) UNIQUE NOT NULL,
        email VARCHAR(255) UNIQUE NOT NULL,
        name VARCHAR(255),
        picture TEXT,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        last_login TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    `);
    console.log('✅ Таблиця users створена');
    
    // Створюємо таблицю пристроїв
    await client.query(`
      CREATE TABLE devices (
        id SERIAL PRIMARY KEY,
        device_id VARCHAR(255) UNIQUE NOT NULL,
        name VARCHAR(255),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    `);
    console.log('✅ Таблиця devices створена');
    
    // Створюємо зв'язну таблицю користувач-пристрій
    await client.query(`
      CREATE TABLE user_devices (
        id SERIAL PRIMARY KEY,
        user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
        device_id INTEGER REFERENCES devices(id) ON DELETE CASCADE,
        is_owner BOOLEAN DEFAULT false,
        added_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(user_id, device_id)
      )
    `);
    console.log('✅ Таблиця user_devices створена');
    
    // Створюємо таблицю історії пристроїв
    await client.query(`
      CREATE TABLE device_history (
        id SERIAL PRIMARY KEY,
        device_id VARCHAR(255),
        relay_state BOOLEAN,
        wifi_rssi INTEGER,
        uptime INTEGER,
        free_heap INTEGER,
        timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    `);
    console.log('✅ Таблиця device_history створена');
    
    // НОВА ТАБЛИЦЯ: Денні дані енергії (зберігаються протягом поточної доби)
    await client.query(`
      CREATE TABLE energy_data (
        id SERIAL PRIMARY KEY,
        device_id VARCHAR(255) NOT NULL,
        power_kw DECIMAL(10,3) NOT NULL,
        energy_kwh DECIMAL(10,3) NOT NULL,
        timestamp TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        created_at DATE NOT NULL DEFAULT CURRENT_DATE,
        
        -- Індекс для швидкого пошуку за device_id та датою
        CONSTRAINT energy_data_device_date_idx UNIQUE (device_id, timestamp)
      )
    `);
    console.log('✅ Таблиця energy_data створена');
    
    // НОВА ТАБЛИЦЯ: Щоденна накопичена енергія (постійне зберігання)
    await client.query(`
      CREATE TABLE daily_energy (
        id SERIAL PRIMARY KEY,
        device_id VARCHAR(255) NOT NULL,
        date DATE NOT NULL,
        total_energy_kwh DECIMAL(10,3) NOT NULL,
        max_power_kw DECIMAL(10,3),
        avg_power_kw DECIMAL(10,3),
        operating_hours DECIMAL(5,2),
        data_points INTEGER DEFAULT 0,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        
        -- Унікальність по пристрою та дню
        CONSTRAINT daily_energy_unique UNIQUE (device_id, date)
      )
    `);
    console.log('✅ Таблиця daily_energy створена');
    
    // Створюємо індекси для кращої продуктивності
    console.log('📇 Створюємо індекси...');
    
    // Існуючі індекси
    await client.query('CREATE INDEX idx_users_google_id ON users(google_id)');
    await client.query('CREATE INDEX idx_users_email ON users(email)');
    await client.query('CREATE INDEX idx_devices_device_id ON devices(device_id)');
    await client.query('CREATE INDEX idx_device_history_device_id_timestamp ON device_history(device_id, timestamp DESC)');
    await client.query('CREATE INDEX idx_user_devices_user_id ON user_devices(user_id)');
    await client.query('CREATE INDEX idx_user_devices_device_id ON user_devices(device_id)');
    
    // Нові індекси для енергетичних даних
    await client.query('CREATE INDEX idx_energy_data_device_id ON energy_data(device_id)');
    await client.query('CREATE INDEX idx_energy_data_timestamp ON energy_data(timestamp DESC)');
    await client.query('CREATE INDEX idx_energy_data_created_at ON energy_data(created_at)');
    await client.query('CREATE INDEX idx_daily_energy_device_id ON daily_energy(device_id)');
    await client.query('CREATE INDEX idx_daily_energy_date ON daily_energy(date DESC)');
    await client.query('CREATE INDEX idx_daily_energy_device_date ON daily_energy(device_id, date DESC)');
    
    console.log('✅ Індекси створено');
    
    // Створюємо функцію для автоматичного видалення старих денних даних
    await client.query(`
      CREATE OR REPLACE FUNCTION delete_old_energy_data()
      RETURNS void AS $$
      BEGIN
        -- Видаляємо дані старше поточної доби
        DELETE FROM energy_data 
        WHERE created_at < CURRENT_DATE;
      END;
      $$ LANGUAGE plpgsql;
    `);
    console.log('✅ Функція автоматичного очищення створена');
    
    // Виводимо інформацію про створені таблиці
    console.log('\n📊 Структура бази даних:');
    
    const tables = await client.query(`
      SELECT table_name 
      FROM information_schema.tables 
      WHERE table_schema = 'public' 
      ORDER BY table_name
    `);
    
    console.log('\nТаблиці:');
    tables.rows.forEach(row => {
      console.log(`  - ${row.table_name}`);
    });
    
    console.log('\n🎉 База даних успішно створена!');
    console.log('\n📋 Нові таблиці для енергетичних даних:');
    console.log('  - energy_data: денні дані (видаляються опівночі)');
    console.log('  - daily_energy: щоденна статистика (зберігається постійно)');
    console.log('\n💡 Тепер можна запускати сервер: npm start');
    
  } catch (error) {
    console.error('❌ Помилка при створенні бази даних:', error.message);
    console.error('\n🔍 Перевірте:');
    console.error('  1. Чи запущений PostgreSQL?');
    console.error('  2. Чи правильні налаштування в .env файлі?');
    console.error('  3. Чи існує база даних iot_devices?');
    console.error('\nЩоб створити базу даних вручну:');
    console.error('  psql -U postgres');
    console.error('  CREATE DATABASE iot_devices;');
    console.error('  CREATE USER iot_user WITH PASSWORD \'Tomwoker159357\';');
    console.error('  GRANT ALL PRIVILEGES ON DATABASE iot_devices TO iot_user;');
    
  } finally {
    client.release();
    pool.end();
  }
}

// Запускаємо скрипт
console.log('🚀 Solar Controller - Database Reset Script');
console.log('==========================================\n');

resetDatabase();