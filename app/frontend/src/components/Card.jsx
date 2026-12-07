export default function Card({ title, subtitle, action, children, className = "" }) {
  return (
    <section className={`card ${className}`}>
      <header className="card-head">
        <div>
          <h2>{title}</h2>
          {subtitle && <p className="sub">{subtitle}</p>}
        </div>
        {action}
      </header>
      {children}
    </section>
  );
}

export function Status({ loading, error, children }) {
  if (error) return <p className="state error">Couldn’t load: {error.message}</p>;
  if (loading) return <p className="state">Loading…</p>;
  return children;
}
