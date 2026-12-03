defmodule Systems.Fund.TransactionModel do
  use Frameworks.Utility.Schema

  import Ecto.Changeset

  alias Systems.Account
  alias Systems.Fund
  alias Systems.License
  alias Systems.Org

  @statuses [:pending, :completed, :failed]

  schema "transactions" do
    field(:transaction_id, :string)
    field(:status, Ecto.Enum, values: @statuses)
    field(:idempotence_key, :string)
    field(:invoice_id, :string)
    field(:subject_count, :integer)
    field(:total_amount, :integer, default: 0)

    belongs_to(:user, Account.User)
    belongs_to(:target_fund, Fund.Model)
    # What the pay-in rests on (`License.Public.check/4`).
    belongs_to(:license, License.Model)
    belongs_to(:org_membership, Org.MembershipModel)

    timestamps()
  end

  @fields ~w(transaction_id status idempotence_key invoice_id subject_count total_amount)a
  @required_fields @fields

  def changeset(%__MODULE__{} = transaction, attrs) do
    transaction
    |> cast(attrs, @fields)
    |> validate_required(@required_fields)
    |> unique_constraint(:idempotence_key)
  end

  def preload_graph(:down), do: [target_fund: Fund.Model.preload_graph(:full)]
  def preload_graph(:up), do: [:user]
end
