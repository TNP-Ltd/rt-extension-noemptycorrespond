use strict;
use warnings;

use RT::Extension::NoEmptyCorrespond::Test tests => undef;

my ( $baseurl, $m ) = RT::Test->started_ok;
ok( $m->login, 'Logged in' );

my $ticket = RT::Test->create_ticket(
    Queue     => 'General',
    Subject   => 'Inline reply',
    Requestor => 'requestor@example.com',
);
ok( $ticket->id, 'Created ticket' );

# Posts what the inline Add Message dialog on the display page sends.
sub post_message {
    return $m->post(
        $baseurl . '/Helpers/TicketUpdate',
        {   id               => $ticket->id,
            InlineAddMessage => 1,
            UpdateContent    => 'Message body',
            @_,
        },
    );
}

sub transaction_count {
    my $type = shift;
    my $txns = $ticket->Transactions;
    $txns->Limit( FIELD => 'Type', VALUE => $type );
    return $txns->Count;
}

diag 'Reply with every recipient unchecked';
{
    my $res = post_message( UpdateType => 'response' );
    is( $res->code, 422, 'Reply without recipients is rejected' );
    $m->next_warning_like( qr/Validation error/, 'Validation error logged' );

    my $trigger = JSON::from_json( $res->header('HX-Trigger') );
    is_deeply(
        $trigger->{actionsChanged}{messages},
        ['Reply to ticket chosen, but no recipients have been selected. Please choose a reciepient of your update.'],
        'Error says no recipients were selected',
    );
    ok( $trigger->{actionsChanged}{isWarning}, 'Error is shown as a warning' );
    is_deeply( $trigger->{validationFailed}, [], 'Form is told validation failed' );
    is( transaction_count('Correspond'), 0, 'No reply recorded' );
}

diag 'Reply with a recipient checked';
{
    my $res = post_message( UpdateType => 'response', TxnSendMailTo => 'requestor@example.com' );
    is( $res->code, 200, 'Reply with a recipient is accepted' );
    is( transaction_count('Correspond'), 1, 'Reply recorded' );
}

diag 'Reply with several recipients checked';
{
    my $res = post_message(
        UpdateType    => 'response',
        TxnSendMailTo => [ 'requestor@example.com', 'other@example.com' ],
    );
    is( $res->code, 200, 'Reply with several recipients is accepted' );
    is( transaction_count('Correspond'), 2, 'Second reply recorded' );
}

diag 'Comment with no recipients';
{
    my $res = post_message( UpdateType => 'private' );
    is( $res->code, 200, 'Comment without recipients is accepted' );
    is( transaction_count('Comment'), 1, 'Comment recorded' );
}

diag 'Inline edit that is not a message';
{
    my $res = $m->post( $baseurl . '/Helpers/TicketUpdate', { id => $ticket->id, Priority => 10 } );
    is( $res->code, 200, 'Inline field edit is not checked for recipients' );
    $ticket->Load( $ticket->id );
    is( $ticket->Priority, 10, 'Priority updated' );
}

done_testing;
