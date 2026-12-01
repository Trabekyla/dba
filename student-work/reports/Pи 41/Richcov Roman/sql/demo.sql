CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    full_name VARCHAR(150) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
COMMENT ON TABLE users IS 'Пользователи системы (участники и организаторы)';
COMMENT ON COLUMN users.email IS 'Уникальный email для входа и уведомлений';

CREATE TABLE venues (
    id SERIAL PRIMARY KEY,
    name VARCHAR(200) NOT NULL,
    address TEXT NOT NULL,
    capacity INT NOT NULL CHECK (capacity > 0)
);
COMMENT ON TABLE venues IS 'Площадки и места проведения мероприятий';
COMMENT ON COLUMN venues.capacity IS 'Максимальная вместимость площадки';

CREATE TABLE events (
    id SERIAL PRIMARY KEY,
    title VARCHAR(250) NOT NULL,
    venue_id INT NOT NULL REFERENCES venues(id) ON DELETE RESTRICT,
    organizer_id INT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    start_time TIMESTAMP NOT NULL,
    end_time TIMESTAMP NOT NULL,
    CONSTRAINT check_event_dates CHECK (end_time > start_time)
);
COMMENT ON TABLE events IS 'Мероприятия, привязанные к площадке и времени';
COMMENT ON COLUMN events.organizer_id IS 'Пользователь-организатор мероприятия';

CREATE TABLE event_registrations (
    event_id INT NOT NULL REFERENCES events(id) ON DELETE CASCADE,
    user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    registered_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) DEFAULT 'confirmed' CHECK (status IN ('confirmed', 'cancelled', 'waitlist')),
    PRIMARY KEY (event_id, user_id)
);
COMMENT ON TABLE event_registrations IS 'Связующая таблица (многие-ко-многим) вместо массива участников';

-- Наполняем тестовыми данными
INSERT INTO users (full_name, email) VALUES
('Алексей Смирнов', 'alexey@example.com'),
('Мария Иванова', 'maria@example.com'),
('Дмитрий Козлов', 'dmitry@example.com');

INSERT INTO venues (name, address, capacity) VALUES
('Конференц-зал «Атриум»', 'ул. Ленина, д. 10', 100),
('Лекторий Технопарка', 'пр-т Мира, д. 45', 40);

INSERT INTO events (title, venue_id, organizer_id, start_time, end_time) VALUES
('Воркшоп по PostgreSQL', 1, 1, '2026-12-10 18:00:00', '2026-12-10 20:30:00');

INSERT INTO event_registrations (event_id, user_id, status) VALUES
(1, 2, 'confirmed'),
(1, 3, 'confirmed');